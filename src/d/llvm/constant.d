module d.llvm.constant;

import d.llvm.global;

import d.ir.constant;
import d.ir.expression;

import util.visitor;

import llvm.c.core;

struct ConstantData {
private:
	LLVMValueRef[string] stringLiterals;
}

struct ConstantGen {
	private GlobalPass pass;
	alias pass this;

	this(GlobalPass pass) {
		this.pass = pass;
	}

	// XXX: lack of multiple alias this, so we do it automanually.
	private {
		@property
		ref LLVMValueRef[string] stringLiterals() {
			return pass.constantData.stringLiterals;
		}
	}

	LLVMValueRef visit(Constant c) {
		return this.dispatch(c);
	}

	LLVMValueRef visit(VoidConstant c) {
		return LLVMGetUndef(typeGen.visit(c.type));
	}

	LLVMValueRef visit(NullConstant c) {
		return llvmNull;
	}

	LLVMValueRef visit(BooleanConstant b) {
		return LLVMConstInt(i1, b.value, false);
	}

	LLVMValueRef visit(IntegerConstant i) {
		import d.ir.type;
		return LLVMConstInt(typeGen.visit(i.type), i.value,
		                    i.type.builtin.isSigned());
	}

	LLVMValueRef visit(FloatConstant f) {
		return LLVMConstReal(typeGen.visit(f.type), f.value);
	}

	LLVMValueRef visit(CharacterConstant c) {
		return LLVMConstInt(typeGen.visit(c.type), c.value, false);
	}

	LLVMValueRef visit(StringConstant s) {
		return buildDString(s.value);
	}

	LLVMValueRef visit(CStringConstant cs) {
		return buildCString(cs.value);
	}

	private auto buildStringConstant(string str)
			in(str.length <= uint.max, "string length must be < uint.max") {
		return stringLiterals.get(str, stringLiterals[str] = {
			auto charArray =
				LLVMConstStringInContext(llvmCtx, str.ptr,
				                         cast(uint) str.length, true);

			auto type = LLVMTypeOf(charArray);
			auto globalVar = LLVMAddGlobal(dmodule, type, ".str");
			LLVMSetInitializer(globalVar, charArray);
			LLVMSetLinkage(globalVar, LLVMLinkage.Private);
			LLVMSetGlobalConstant(globalVar, true);
			LLVMSetUnnamedAddress(globalVar, LLVMUnnamedAddr.Global);

			auto zero = LLVMConstInt(i32, 0, true);
			LLVMValueRef[2] indices = [zero, zero];
			return LLVMConstInBoundsGEP2(type, globalVar, indices.ptr,
			                             indices.length);
		}());
	}

	auto buildCString(string str) {
		import std.string;
		auto cstr = str.toStringz()[0 .. str.length + 1];
		return buildStringConstant(cstr);
	}

	auto buildDString(string str) {
		LLVMValueRef[2] slice =
			[LLVMConstInt(i64, str.length, false), buildStringConstant(str)];
		return
			LLVMConstStructInContext(llvmCtx, slice.ptr, slice.length, false);
	}

	LLVMValueRef visit(ArrayConstant a) {
		import std.algorithm, std.array;
		auto elts = a.elements.map!(e => visit(e)).array();

		auto t = typeGen.visit(a.type.element);
		return LLVMConstArray(t, elts.ptr, cast(uint) elts.length);
	}

	LLVMValueRef visit(AggregateConstant a) {
		import std.algorithm, std.array;
		auto elts = a.elements.map!(e => visit(e)).array();

		auto t = typeGen.visit(a.type);
		return LLVMConstNamedStruct(t, elts.ptr, cast(uint) elts.length);
	}

	LLVMValueRef visit(UnionConstant u) {
		auto t = typeGen.visit(u.type);
		if (u.value is null) {
			return LLVMConstNull(t);
		}

		LLVMValueRef[3] fields;
		uint elementCount = LLVMCountStructElementTypes(t);

		auto hasContext = u.type.dunion.hasContext;
		if (hasContext) {
			fields[0] = llvmNull;
		}

		fields[hasContext] = visit(u.value);

		auto padIndex = hasContext + 1;
		if (padIndex < elementCount) {
			auto pt = LLVMStructGetTypeAtIndex(t, padIndex);
			fields[padIndex] = LLVMConstNull(pt);
		}

		return
			LLVMConstStructInContext(llvmCtx, fields.ptr, elementCount, false);
	}

	LLVMValueRef visit(SplatConstant s) {
		import std.algorithm, std.array;
		auto elts = s.elements.map!(e => visit(e)).array();

		return LLVMConstStructInContext(llvmCtx, elts.ptr,
		                                cast(uint) elts.length, false);
	}

	LLVMValueRef visit(CastConstant c) {
		auto value = visit(c.value);
		auto type = typeGen.visit(c.type);

		import d.ir.common;
		final switch (c.kind) with (CastKind) {
			case Exact, Qual:
				return value;

			case Bit:
				return LLVMConstBitCast(value, type);

			case Trunc:
				return LLVMConstTrunc(value, type);

			case UPad:
				return
					LLVMConstInt(type, LLVMConstIntGetZExtValue(value), false);

			case SPad:
				return
					LLVMConstInt(type, LLVMConstIntGetSExtValue(value), true);

			case SignedToPointer:
				value =
					LLVMConstInt(i64, LLVMConstIntGetSExtValue(value), true);
				goto case UnsignedToPointer;

			case UnsignedToPointer:
				return LLVMConstIntToPtr(value, type);

			case PointerToInt:
				return LLVMConstPtrToInt(value, type);

			case IntToBool, PointerToBool:
				return LLVMConstInt(type, !LLVMIsNull(value), false);

			case FloatTrunc, FloatExtend, FloatToSigned, FloatToUnsigned:
			case SignedToFloat, UnsignedToFloat:
				assert(0, "Floating point casts are not implemented.");

			case Down:
				assert(0, "A downcast is not a constant.");

			case Invalid:
				assert(0, "Invalid cast");
		}
	}

	LLVMValueRef visit(FunctionConstant f) {
		return declare(f.fun);
	}

	LLVMValueRef visit(GlobalConstant c) {
		return declare(c.symbol);
	}

	LLVMValueRef visit(TypeidConstant tc) {
		auto t = tc.argument.getCanonical();

		import d.ir.type;
		assert(t.kind == TypeKind.Class, "Not implemented.");

		// Ensure that the thing is generated.
		return getClassInfo(t.dclass);
	}

	// XXX: This should be removed at some point, but to ease transition.
	LLVMValueRef visit(Expression e) {
		if (auto ce = cast(ConstantExpression) e) {
			return visit(ce.value);
		}

		import std.format;
		assert(0, format!"Expected a constant expression, not %s."(typeid(e)));
	}
}
