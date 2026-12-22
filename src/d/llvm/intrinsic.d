module d.llvm.intrinsic;

import d.llvm.local;

import d.ir.expression;

import llvm.c.core;

struct IntrinsicGen {
	private LocalPass pass;
	alias pass this;

	this(LocalPass pass) {
		this.pass = pass;
	}

	LLVMValueRef build(Intrinsic i, Expression[] args) {
		import d.llvm.expression, std.algorithm, std.range;
		return build(i, args.map!(a => ExpressionGen(pass).visit(a)).array());
	}

	LLVMValueRef build(Intrinsic i, LLVMValueRef[] args) {
		final switch (i) with (Intrinsic) {
			case None:
				assert(0, "invalid intrinsic");

			case Expect:
				return expect(args);

			case Likely:
				return likely(args);

			case Unlikely:
				return unlikely(args);

			case Alloca:
				return alloca(args);

			case PopCount:
				return ctpop(args);

			case CountLeadingZeros:
				return ctlz(args);

			case CountTrailingZeros:
				return cttz(args);

			case ByteSwap:
				return bswap(args);

			case FetchAdd:
				return fetchOp(LLVMAtomicRMWBinOp.Add, args);

			case FetchSub:
				return fetchOp(LLVMAtomicRMWBinOp.Sub, args);

			case FetchAnd:
				return fetchOp(LLVMAtomicRMWBinOp.And, args);

			case FetchOr:
				return fetchOp(LLVMAtomicRMWBinOp.Or, args);

			case FetchXor:
				return fetchOp(LLVMAtomicRMWBinOp.Xor, args);

			case CompareAndSwap:
				return cas(false, args);

			case CompareAndSwapWeak:
				return cas(true, args);

			case ReadCycleCounter:
				return readCycleCounter(args);

			case ReadFramePointer:
				return readFramePointer(args);
		}
	}

	LLVMValueRef expect(LLVMValueRef[] args)
			in(args.length == 2, "Invalid argument count") {
		return expect(args[0], args[1]);
	}

	LLVMValueRef likely(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		return expect(args[0], LLVMConstInt(i1, true, false));
	}

	LLVMValueRef unlikely(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		return expect(args[0], LLVMConstInt(i1, false, false));
	}

	LLVMValueRef expect(LLVMValueRef v, LLVMValueRef e) {
		LLVMValueRef[2] args = [v, e];
		return callOverloaded("llvm.expect", args);
	}

	auto alloca(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		auto ptr = LLVMBuildArrayAlloca(builder, i8, args[0], "");
		LLVMSetAlignment(ptr, 16);
		return ptr;
	}

	LLVMValueRef ctpop(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		return callOverloaded("llvm.ctpop", args);
	}

	LLVMValueRef ctlz(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		return countZeros("llvm.ctlz", args[0]);
	}

	LLVMValueRef cttz(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		return countZeros("llvm.cttz", args[0]);
	}

	LLVMValueRef bswap(LLVMValueRef[] args)
			in(args.length == 1, "Invalid argument count") {
		return callOverloaded("llvm.bswap", args);
	}

	LLVMValueRef fetchOp(LLVMAtomicRMWBinOp op, LLVMValueRef[] args)
			in(args.length == 2, "Invalid argument count") {
		auto ptr = args[0];
		auto value = args[1];
		auto ordering = LLVMAtomicOrdering.SequentiallyConsistent;
		return LLVMBuildAtomicRMW(builder, op, ptr, value, ordering, false);
	}

	LLVMValueRef cas(bool weak, LLVMValueRef[] args)
			in(args.length == 3, "Invalid argument count") {
		return cas(weak, args[0], args[1], args[2],
		           LLVMAtomicOrdering.SequentiallyConsistent);
	}

	LLVMValueRef cas(bool weak, LLVMValueRef ptr, LLVMValueRef old,
	                 LLVMValueRef val, LLVMAtomicOrdering ordering) {
		auto i = LLVMBuildAtomicCmpXchg(builder, ptr, old, val, ordering,
		                                ordering, false);
		LLVMSetWeak(i, weak);
		return i;
	}

	LLVMValueRef readCycleCounter(LLVMValueRef[] args)
			in(args.length == 0, "Invalid argument count") {
		return call("llvm.readcyclecounter", [], args);
	}

	LLVMValueRef readFramePointer(LLVMValueRef[] args)
			in(args.length == 0, "Invalid argument count") {
		auto zero = LLVMConstInt(i32, 0, false);
		return call("llvm.frameaddress", (&llvmPtr)[0 .. 1], (&zero)[0 .. 1]);
	}

private:
	// The result of ctlz and cttz is poison for 0 if the flag is set.
	LLVMValueRef countZeros(string name, LLVMValueRef n) {
		LLVMValueRef[2] args = [n, LLVMConstInt(i1, false, false)];
		return callOverloaded(name, args);
	}

	// Calls an intrinsic overloaded on the type of its first argument.
	LLVMValueRef callOverloaded(string name, LLVMValueRef[] args) {
		auto t = LLVMTypeOf(args[0]);
		return call(name, (&t)[0 .. 1], args);
	}

public:
	LLVMValueRef call(string name, LLVMTypeRef[] overloads,
	                  LLVMValueRef[] args) {
		auto id = LLVMLookupIntrinsicID(name.ptr, name.length);
		assert(id != 0, "Unknown intrinsic " ~ name);

		auto fun = LLVMGetIntrinsicDeclaration(dmodule, id, overloads.ptr,
		                                       overloads.length);
		auto t = LLVMGlobalGetValueType(fun);
		return LLVMBuildCall2(builder, t, fun, args.ptr, cast(uint) args.length,
		                      "");
	}
}
