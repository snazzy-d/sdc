module d.llvm.evaluator;

import d.llvm.codegen;

import d.ir.constant;
import d.ir.symbol;
import d.ir.value;

import d.semantic.evaluator;

import util.visitor;

import llvm.c.core;

// In order to JIT, we redirect some call from libsdrt to druntime.
extern(C) {
	/**
	 * Memory allocation, forward to GC
	 */
	void* __sd_gc_alloc(size_t size) {
		import core.memory;
		return GC.malloc(size);
	}

	void* __sd_gc_array_alloc(size_t size) {
		import core.memory;
		return GC.malloc(size);
	}

	/**
	 * Forward bound check routines.
	 */
	void _d_arraybounds(string, int);
	void __sd_array_outofbounds(string file, int line) {
		_d_arraybounds(file, line);
	}

	/**
	 * Forward contract routines.
	 */
	void _d_assert(string, int);
	void __sd_assert_fail(string file, int line) {
		_d_assert(file, line);
	}

	void _d_assert_msg(string, string, int);
	void __sd_assert_fail_msg(string msg, string file, int line) {
		_d_assert_msg(msg, file, line);
	}

	/**
	 * Assemblies from the runtime.
	 */
	void __sd_gc_push_registers(void delegate());
	immutable __anchor_sd_gc_push_registers = &__sd_gc_push_registers;

	/**
	 * Exception facilities are using a subset of libsdrt compiled with
	 * DMD called libsdmd. We need to anchor some functions here.
	 */
	void __sd_eh_throw(void*);
	immutable __anchor_sd_eh_throw = &__sd_eh_throw;

	/**
	 * GC hooks.
	 */
	void __sd_gc_pre_suspend_hook(void* stackTop) {}
	void __sd_gc_post_suspend_hook() {}
	void __sd_gc_pre_stop_the_world_hook() {}
	void __sd_gc_post_restart_the_world_hook() {}

	/**
	 * This is defintively not correct, but we don't expect
	 * to collect using the JITed GC.
	 */
	void __sd_gc_global_scan() {
		assert(0, "Do not run __sd_gc_global_scan in the evaluator!");
	}
}

final class LLVMEvaluator : Evaluator {
private:
	import d.llvm.backend;
	LLVMBackend backend;

	import llvm.c.lljit;
	LLVMOrcLLJITRef engine;
	uint evaluations;

	// The JIT owns the context of its modules, so it cannot be the backend's.
	import llvm.c.orc;
	LLVMOrcThreadSafeContextRef threadSafeContext;
	LLVMContextRef llvmCtx;

	import d.llvm.type;
	TypeGenData typeGenData;

public:
	this(LLVMBackend backend) {
		this.backend = backend;

		import d.llvm.engine;
		engine = createJIT();

		llvmCtx = LLVMContextCreate();
		threadSafeContext =
			LLVMOrcCreateNewThreadSafeContextFromLLVMContext(llvmCtx);
	}

	~this() {
		import d.llvm.engine;
		destroyJIT(engine);
		LLVMOrcDisposeThreadSafeContext(threadSafeContext);
	}

	Constant evaluate(Value value) {
		if (auto c = getConstant(value)) {
			return c;
		}

		import d.ir.type;
		auto t = value.type;
		if (t.kind == TypeKind.Error) {
			return t.error.constant;
		}

		static Constant repack(CodeGen pass, Value value, void[] buffer) {
			scope(failure) {
				import std.stdio;
				stderr.writefln!"Failed to repack value %s type %s."(
					value.toString(pass.context),
					value.type.toString(pass.context)
				);
			}

			return JitRepacker(pass, buffer).visit(value.type);
		}

		// We agressively JIT all CTFE.
		return jit!repack(value);
	}

	ulong evalIntegral(Value value) in {
		auto t = value.type.getCanonicalAndPeelEnum();
		assert(t.kind == TypeKind.Builtin);

		auto bt = t.builtin;
		assert(isIntegral(bt) || bt == BuiltinType.Bool);
	} do {
		auto c = getConstant(value);
		if (auto i = cast(IntegerConstant) c) {
			return i.value;
		}

		if (auto b = cast(BooleanConstant) c) {
			return b.value;
		}

		static ulong repack(ulong r) {
			return r;
		}

		return jit!(repack, JitReturn.Direct)(value);
	}

	string evalString(Value value) in {
		auto t = value.type.getCanonical();
		assert(t.kind = TypeKind.Slice);

		auto et = t.element.getCanonical();
		assert(et.builtin = BuiltinType.Char);
	} do {
		if (auto s = cast(StringConstant) getConstant(value)) {
			return s.value;
		}

		static string repack(CodeGen pass, Value value, void[] p)
				in(p.length == string.sizeof) {
			auto s = *(cast(string*) p.ptr);
			return s.idup;
		}

		return jit!repack(value);
	}

	// A constant needs no evaluation.
	private static Constant getConstant(Value value) {
		return (value.isConstant() && !value.hasAddress())
			? value.constant
			: null;
	}

	private
	auto jit(alias handler, JitReturn R = JitReturn.Indirect)(Value value) {
		// Evaluations can start while another one generates code, so each
		// generates code with a CodeGen of its own.
		auto pass = backend.createCodeGen(llvmCtx, &typeGenData);
		scope(exit) destroy(pass);

		// Functions stay in the JIT, so each needs a name of its own.
		import std.format;
		auto name = format!"__ctfe.%s"(evaluations++);

		return JitEvaluator(pass, engine, threadSafeContext)
			.jit!(handler, R)(value, name);
	}

	auto runUnittests(Module[] modules) {
		auto pass = backend.createCodeGen(llvmCtx, &typeGenData);
		scope(exit) destroy(pass);

		// We do all the code generation as a first pass so we
		// avoid JITing multiple variations of the same code.
		static struct Test {
			Function unit;
			string stub;
		}

		Test[] tests;
		auto jitEvaluator = JitEvaluator(pass, engine, threadSafeContext);
		foreach (m; modules) {
			foreach (t; m.tests) {
				tests ~= Test(t, jitEvaluator.createStub(t));
			}
		}

		import d.llvm.engine;
		import d.llvm.global;
		GlobalGen(pass, Mode.Eager).finalize!isMissing(engine);

		backend.runLLVMPasses(pass.dmodule);

		// Now that we generated the IR, we run the unittests.
		addModule(engine, threadSafeContext, pass.releaseModule());

		struct Result {
			import std.bitmanip;
			mixin(taggedClassRef!(
				// sdfmt off
				Function, "test",
				bool, "pass", 1,
				// sdfmt on
			));

			this(Function test, bool pass) {
				this.test = test;
				this.pass = pass;
			}
		}

		Result[] results;

		foreach (t; tests) {
			// Check the return value and report.
			// TODO: We need to make a specific report of the failure
			// if indeed there is failure.
			bool passed = !runFunction!ulong(engine, t.stub);
			results ~= Result(t.unit, passed);
		}

		return results;
	}
}

private:

struct JitEvaluator {
	CodeGen pass;
	alias pass this;

	import llvm.c.lljit;
	LLVMOrcLLJITRef engine;

	import llvm.c.orc;
	LLVMOrcThreadSafeContextRef threadSafeContext;

	string createStub(Function f) {
		import d.llvm.global;
		auto globalGen = GlobalGen(pass, Mode.Eager);

		// Make sure the function we want to call is ready to go.
		auto callee = globalGen.declare(f);

		// Generate function's body. Warning: horrible hack.
		import d.llvm.local;
		auto lg = LocalGen(&globalGen);
		auto builder = lg.builder;

		auto funType = LLVMFunctionType(i64, null, 0, false);
		auto fun = LLVMAddFunction(dmodule, "__unittest", funType);

		// Personality function to handle exceptions.
		LLVMSetPersonalityFn(fun,
		                     globalGen.declare(pass.object.getPersonality()));

		auto callBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "call");
		auto thenBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "then");
		auto lpBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "lp");

		LLVMPositionBuilderAtEnd(builder, callBB);
		LLVMBuildInvoke2(builder, funType, callee, null, 0, thenBB, lpBB, "");

		LLVMPositionBuilderAtEnd(builder, thenBB);
		LLVMBuildRet(builder, LLVMConstInt(i64, 0, false));

		// Build the landing pad.
		LLVMTypeRef[2] lpTypes = [llvmPtr, i32];
		auto lpType = LLVMStructTypeInContext(llvmCtx, lpTypes.ptr,
		                                      lpTypes.length, false);

		LLVMPositionBuilderAtEnd(builder, lpBB);
		auto landingPad = LLVMBuildLandingPad(builder, lpType, null, 1, "");

		LLVMAddClause(landingPad, llvmNull);

		// We don't care about cleanup for now.
		LLVMBuildRet(builder, LLVMConstInt(i64, 1, false));

		size_t length;
		auto name = LLVMGetValueName2(fun, &length);
		return name[0 .. length].idup;
	}

	auto jit(alias handler, JitReturn R)(Value value, string name) {
		scope(failure) {
			// The module is null once the JIT takes it.
			if (dmodule !is null) {
				LLVMDumpModule(dmodule);
			}
		}

		// Create a global variable to hold the returned blob.
		import d.llvm.type;
		auto type = TypeGen(pass).visit(value.type);

		static if (R == JitReturn.Direct) {
			auto returnType = i64;
		} else {
			auto buffer = LLVMAddGlobal(dmodule, type, "__ctBuf");
			LLVMSetInitializer(buffer, LLVMGetUndef(type));

			// Every evaluation defines a __ctBuf, and the JIT keeps them all.
			LLVMSetLinkage(buffer, LLVMLinkage.Private);

			auto size = LLVMABISizeOfType(targetData, type);
			auto returnType = llvmPtr;
		}

		// Generate function signature.
		import std.string;
		auto funType = LLVMFunctionType(returnType, null, 0, false);
		auto fun = LLVMAddFunction(dmodule, name.toStringz(), funType);

		// Generate function's body. Warning: horrible hack.
		import d.llvm.global;
		auto globalGen = GlobalGen(pass, Mode.Eager);

		import d.llvm.local;
		auto lg = LocalGen(&globalGen);
		auto builder = lg.builder;

		auto bodyBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "");
		LLVMPositionBuilderAtEnd(builder, bodyBB);

		import d.llvm.value;
		auto generated = ValueGen(&lg).visit(value);

		static if (R == JitReturn.Direct) {
			LLVMBuildRet(builder, LLVMBuildSExt(builder, generated, i64, ""));
		} else {
			LLVMBuildStore(builder, generated, buffer);
			LLVMBuildRet(builder, buffer);
		}

		// Asking the JIT is cheaper than generating its functions again.
		import d.llvm.engine;
		globalGen.finalize!isMissing(engine);

		addModule(engine, threadSafeContext, releaseModule());

		static if (R == JitReturn.Direct) {
			return handler(runFunction!ulong(engine, name));
		} else {
			auto result = runFunction!(void*)(engine, name);
			return handler(pass, value, result[0 .. size]);
		}
	}
}

enum JitReturn {
	Direct,
	Indirect,
}

struct JitRepacker {
	CodeGen pass;
	alias pass this;

	void[] buffer;

	this(CodeGen pass, void[] buffer) {
		this.pass = pass;
		this.buffer = buffer;
	}

	import d.ir.type, d.ir.symbol;
	Constant visit(Type t) in {
		import d.llvm.type;
		auto size = LLVMABISizeOfType(targetData, TypeGen(pass).visit(t));

		import std.format;
		assert(
			size == buffer.length,
			format!"Buffer of length %s provided when %s was expected!"(
				buffer.length, size)
		);
	} out(result) {
		// FIXME: This does not always pass now.
		// assert(result.type == t, "Result type do not match");
		assert(buffer.length == 0, "Remaining data in the buffer!");
	} do {
		return t.accept(this);
	}

	T get(T)() {
		scope(exit) buffer = buffer[T.sizeof .. $];
		return *(cast(T*) buffer.ptr);
	}

	Constant visit(BuiltinType t) {
		ulong raw;
		switch (t) with (BuiltinType) {
			case Bool:
				return new BooleanConstant(get!bool());

			case Byte, Ubyte:
				raw = get!ubyte();
				goto HandleIntegral;

			case Short, Ushort:
				raw = get!ushort();
				goto HandleIntegral;

			case Int, Uint:
				raw = get!uint();
				goto HandleIntegral;

			case Long, Ulong:
				raw = get!ulong();
				goto HandleIntegral;

			HandleIntegral:
				return new IntegerConstant(raw, t);

			default:
				assert(0, "Not implemented.");
		}
	}

	Constant visitPointerOf(Type t) {
		assert(0, "Not implemented.");
	}

	Constant visitSliceOf(Type t) {
		if (t.kind == TypeKind.Builtin && t.builtin == BuiltinType.Char
			    && t.qualifier == TypeQualifier.Immutable) {
			return new StringConstant(get!string().idup);
		}

		assert(0, "Not Implemented.");
	}

	Constant visitArrayOf(uint size, Type t) {
		import d.llvm.type;
		uint elementSize =
			cast(uint) LLVMABISizeOfType(targetData, TypeGen(pass).visit(t));

		Constant[] elements;
		elements.reserve(size);

		uint index = 0;

		auto x = buffer;
		scope(exit) buffer = x[index .. $];

		foreach (i; 0 .. size) {
			buffer = x[index .. index + elementSize];
			elements ~= visit(t);

			index += elementSize;
		}

		return new ArrayConstant(t, elements);
	}

	Constant visit(Struct s) {
		import d.llvm.type;
		auto type = TypeGen(pass).visit(s);

		auto size = LLVMABISizeOfType(targetData, type);
		auto count = LLVMCountStructElementTypes(type);

		Constant[] elements;
		elements.reserve(count);

		auto x = buffer;
		scope(exit) buffer = x[size .. $];

		foreach (size_t idx, f; s.fields) {
			auto i = cast(uint) idx;
			assert(i == idx);

			assert(f.index == i, "Fields are out of order!");
			auto t = f.type;

			auto start = LLVMOffsetOfElement(targetData, type, i);
			auto elementType = LLVMStructGetTypeAtIndex(type, i);

			auto fieldSize = LLVMABISizeOfType(targetData, elementType);
			auto stop = start + fieldSize;

			buffer = x[start .. stop];
			elements ~= visit(t);
		}

		return new AggregateConstant(s, elements);
	}

	Constant visit(Class c) {
		assert(0, "Not Implemented.");
	}

	Constant visit(Enum e) {
		import d.ir.common;
		return new CastConstant(CastKind.Bit, Type.get(e), visit(e.type));
	}

	Constant visit(TypeAlias a) {
		// TODO: build implicit cast.
		return visit(a.type);
	}

	Constant visit(Interface i) {
		assert(0, "Not Implemented.");
	}

	Constant visit(Union u) {
		assert(0, "Not Implemented.");
	}

	Constant visit(Function f) {
		assert(0, "Not Implemented.");
	}

	Constant visit(Type[] splat) {
		assert(0, "Not Implemented.");
	}

	Constant visit(FunctionType f) {
		assert(0, "Not Implemented.");
	}

	Constant visit(Pattern p) {
		assert(0, "Not implemented.");
	}

	import d.ir.error;
	Constant visit(CompileError e) {
		assert(0, "Not implemented.");
	}
}
