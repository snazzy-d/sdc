module d.llvm.global;

import d.llvm.codegen;
import d.llvm.debuginfo;

import d.ir.symbol;

import llvm.c.core;

// Conflict with Interface in object.di
alias Interface = d.ir.symbol.Interface;

enum Mode {
	Lazy,
	Eager,
}

struct GlobalData {
private:
	LLVMValueRef[ValueSymbol] globals;

	Class classInfoClass;
	LLVMValueRef[Class] classInfos;

	import d.llvm.local;
	import container.set;

	// FIXME: Set iterates in hash order, but the order functions are queued
	// in is the order they are defined in. Use a Map from functions to their
	// contexts once it keeps insertion order.
	Pending[] pending;
	Set!Function queued;
}

alias GlobalPass = GlobalGen*;

struct GlobalGen {
	CodeGen pass;
	alias pass this;

	// TODO: Move whatever uses mode in LocalGen here.
	// private:
	Mode mode;

public:
	this(CodeGen pass, Mode mode = Mode.Lazy) {
		this.pass = pass;
		this.mode = mode;

		// Make sure globals are initialized.
		globals[null] = null;
		globals.remove(null);
	}

	@property
	ref LLVMValueRef[ValueSymbol] globals() {
		return globalData.globals;
	}

	import d.llvm.local;
	@property
	ref Pending[] pending() {
		return globalData.pending;
	}

	import container.set;
	@property
	ref Set!Function queued() {
		return globalData.queued;
	}

	@property
	ref Class classInfoClass() {
		return globalData.classInfoClass;
	}

	@property
	ref LLVMValueRef[Class] classInfos() {
		return globalData.classInfos;
	}

	@property
	auto typeGen() {
		import d.llvm.type;
		return TypeGen(pass);
	}

	void define(Module m) {
		// Dump module content on failure (for debug purpose).
		scope(failure) LLVMDumpModule(dmodule);

		DebugInfoScopeGen(&this).define(m);
		foreach (s; m.members) {
			define(s);
		}

		finalize();
	}

	/**
	 * Defines the functions declared, one after the other rather than
	 * recursively, resolves the debug infos and checks the module.
	 */
	void finalize() {
		static always(LLVMValueRef fun) {
			return true;
		}

		finalize!always();
	}

	/**
	 * Same as above, but only defines the functions for which
	 * needsDefinition(args, fun) is true.
	 */
	void finalize(alias needsDefinition, T...)(T args) {
		import d.llvm.local;
		while (pending.length > 0) {
			auto p = pending[$ - 1];
			pending = pending[0 .. $ - 1];
			pending.assumeSafeAppend();

			auto fun = globals[p.f];
			if (needsDefinition(args, fun)) {
				LocalGen(&this, null, p.contexts).defineLinkOnce(p.f, fun);
			}
		}

		debugInfoData.finalize();
		checkModule();
	}

	auto checkModule() {
		char* errorPtr;

		import llvm.c.analysis;
		if (!LLVMVerifyModule(dmodule, LLVMVerifierFailureAction.ReturnStatus,
		                      &errorPtr)) {
			return;
		}

		scope(exit) LLVMDisposeMessage(errorPtr);

		import core.stdc.string;
		auto error = errorPtr[0 .. strlen(errorPtr)].idup;
		throw new Exception(error);
	}

	void define(Symbol s) in(s.step == Step.Processed) {
		if (auto f = cast(Function) s) {
			define(f);
		} else if (auto t = cast(Template) s) {
			define(t);
		} else if (auto a = cast(Aggregate) s) {
			define(a);
		} else if (auto g = cast(GlobalVariable) s) {
			define(g);
		} else {
			// Some symbol just don't need to generate anything, suck as TypeAlias.
			import std.format;
			assert(true, format!"%s is not supported!"(typeid(s)));
		}
	}

	LLVMValueRef declare(Function f)
			in(!f.hasContext, "Function must not have context!") {
		import d.llvm.local;
		return LocalGen(&this).declare(f);
	}

	LLVMValueRef define(Function f)
			in(!f.hasContext, "Function must not have context!") {
		import d.llvm.local;
		return LocalGen(&this).define(f);
	}

	void define(Template t) {
		foreach (i; t.instances) {
			if (i.hasThis || i.hasContext) {
				continue;
			}

			foreach (m; i.members) {
				import d.llvm.local;
				LocalGen(&this).define(m);
			}
		}
	}

	LLVMTypeRef define(Aggregate a) in(a.step == Step.Processed) {
		if (auto s = cast(Struct) a) {
			return define(s);
		}

		if (auto c = cast(Class) a) {
			return define(c);
		}

		if (auto u = cast(Union) a) {
			return define(u);
		}

		if (auto i = cast(Interface) a) {
			return define(i);
		}

		import std.format;
		assert(0, format!"Aggregate type %s is not supported."(typeid(a)));
	}

	LLVMTypeRef define(Struct s) in(s.step == Step.Processed) {
		foreach (m; s.members) {
			define(m);
		}

		return typeGen.visit(s);
	}

	LLVMTypeRef define(Class c) in(c.step == Step.Processed) {
		// If we are in eager mode, make sure the parent is defined too.
		if (mode == Mode.Eager && c !is c.base) {
			define(c.base);
		}

		// Define virtual methods.
		foreach (m; c.methods) {
			// We don't want to define inherited methods in childs.
			if (!m.hasThis || m.type.parameters[0].getType().dclass is c) {
				define(m);
			}
		}

		// Generate the ClassInfo so we have it even if it is not used.
		// getClassInfo(c);

		// Anything else that could be in there.
		foreach (m; c.members) {
			define(m);
		}

		return typeGen.visit(c);
	}

	LLVMTypeRef define(Union u) in(u.step == Step.Processed) {
		foreach (m; u.members) {
			define(m);
		}

		return typeGen.visit(u);
	}

	LLVMTypeRef define(Interface i) in(i.step == Step.Processed) {
		return typeGen.visit(i);
	}

	private LLVMValueRef genPrimaries(Class c, string mangle) {
		auto count = c.primaries.length;
		auto typeSize = LLVMConstInt(i64, count, false);

		if (count == 0) {
			LLVMValueRef[2] elts = [typeSize, llvmNull];
			return
				LLVMConstStructInContext(llvmCtx, elts.ptr, elts.length, false);
		}

		import std.algorithm, std.array;
		auto parents = c.primaries.map!(p => getClassInfo(p)).array();
		auto gen = LLVMConstArray2(llvmPtr, parents.ptr, count);

		import std.string;
		auto primaries = LLVMAddGlobal(dmodule, LLVMTypeOf(gen),
		                               toStringz(mangle ~ ".primaries"));
		LLVMSetInitializer(primaries, gen);
		LLVMSetGlobalConstant(primaries, true);
		LLVMSetUnnamedAddress(primaries, LLVMUnnamedAddr.Global);
		LLVMSetLinkage(primaries, LLVMLinkage.LinkOnceODR);

		LLVMValueRef[2] elts = [typeSize, primaries];
		return LLVMConstStructInContext(llvmCtx, elts.ptr, elts.length, false);
	}

	LLVMValueRef getClassInfo(Class c) in(c.step >= Step.Signed) {
		if (auto ti = c in classInfos) {
			return *ti;
		}

		if (!classInfoClass) {
			classInfoClass = pass.object.getClassInfo();
		}

		auto classInfoStruct = typeGen.getClassStructure(classInfoClass);

		auto methodCount = c.methods.length;
		auto vtblArray = LLVMArrayType2(llvmPtr, methodCount);

		LLVMTypeRef[2] classMetadataElts = [classInfoStruct, vtblArray];
		auto metadataStruct =
			LLVMStructTypeInContext(llvmCtx, classMetadataElts.ptr,
			                        classMetadataElts.length, false);

		import std.string;
		auto mangle = c.mangle.toString(context);
		auto metadata = LLVMAddGlobal(dmodule, metadataStruct,
		                              toStringz(mangle ~ ".typeid"));
		classInfos[c] = metadata;

		LLVMValueRef[2] classInfoData =
			[getVtbl(classInfoClass), genPrimaries(c, mangle)];
		auto classInfoGen =
			LLVMConstNamedStruct(classInfoStruct, classInfoData.ptr,
			                     classInfoData.length);

		import std.algorithm, std.array;
		auto methods = c.methods.map!(m => declare(m)).array();
		auto vtbl = LLVMConstArray2(llvmPtr, methods.ptr, methodCount);

		LLVMValueRef[2] classDataData = [classInfoGen, vtbl];
		auto metadataGen =
			LLVMConstStructInContext(llvmCtx, classDataData.ptr,
			                         classDataData.length, false);

		LLVMSetInitializer(metadata, metadataGen);
		LLVMSetGlobalConstant(metadata, true);
		LLVMSetLinkage(metadata, LLVMLinkage.LinkOnceODR);

		return metadata;
	}

	/**
	 * Objects point to the virtual methods of their class, which follow its
	 * ClassInfo, so method indices do not depend on the size of ClassInfo.
	 */
	LLVMValueRef getVtbl(Class c) {
		auto classInfo = getClassInfo(c);
		auto offset = LLVMOffsetOfElement(targetData,
		                                  LLVMGlobalGetValueType(classInfo), 1);
		return LLVMConstPtrAdd(classInfo, LLVMConstInt(i64, offset, false),
		                       LLVMGEPFlagInBounds);
	}

	LLVMValueRef declare(GlobalVariable g) {
		auto var = globals.get(g, createStorage(g));

		if (g.inTemplate || mode == Mode.Eager) {
			if (maybeDefine(g, var)) {
				LLVMSetLinkage(var, LLVMLinkage.LinkOnceODR);
			}
		}

		return var;
	}

	LLVMValueRef define(GlobalVariable g) {
		auto var = declare(g);
		if (maybeDefine(g, var)) {
			return var;
		}

		import std.format;
		assert(
			LLVMGetLinkage(var) == LLVMLinkage.LinkOnceODR,
			format!"Global variable %s already defined!"(
				g.mangle.toString(context))
		);

		LLVMSetLinkage(var, LLVMLinkage.External);
		return var;
	}

	bool maybeDefine(GlobalVariable g, LLVMValueRef var) {
		if (LLVMGetInitializer(var)) {
			return false;
		}

		import d.llvm.constant;
		auto value = ConstantGen(&this).visit(g.value);

		// Store the initial value into the global variable.
		LLVMSetInitializer(var, value);
		return true;
	}

	private LLVMValueRef createStorage(GlobalVariable g) {
		auto qualifier = g.type.qualifier;

		import d.llvm.type;
		auto type = typeGen.visit(g.type);

		auto var = LLVMAddGlobal(dmodule, type, g.mangle.toStringz(context));
		globals[g] = var;

		// Depending on the type qualifier,
		// make it thread local/ constant or nothing.
		final switch (qualifier) with (TypeQualifier) {
			case Mutable, Inout, Const:
				LLVMSetThreadLocal(var, true);
				break;

			case Shared, ConstShared:
				break;

			case Immutable:
				LLVMSetGlobalConstant(var, true);
				break;
		}

		return var;
	}
}
