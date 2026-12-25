module d.llvm.engine;

import llvm.c.core;
import llvm.c.executionEngine;
import llvm.c.lljit;
import llvm.c.orc;

import d.llvm.error;

auto createExecutionEngine(LLVMModuleRef dmodule) {
	LLVMExecutionEngineRef ee;
	checkLLVMError(
		e => LLVMCreateMCJITCompilerForModule(&ee, dmodule, null, 0, e));
	return ee;
}

void destroyExecutionEngine(LLVMExecutionEngineRef ee, LLVMModuleRef dmodule) {
	LLVMModuleRef outMod;
	checkLLVMError(e => LLVMRemoveModule(ee, dmodule, &outMod, e));
	LLVMDisposeExecutionEngine(ee);
}

/**
 * Calls a function of the module that takes no argument.
 */
R runFunction(R)(LLVMExecutionEngineRef ee, LLVMValueRef fun) {
	size_t length;
	auto name = LLVMGetValueName2(fun, &length);

	alias F = extern(C) R function();
	auto f = cast(F) LLVMGetFunctionAddress(ee, name);
	return f();
}

auto createJIT() {
	LLVMOrcJITTargetMachineBuilderRef jtmb;
	checkLLVMError(LLVMOrcJITTargetMachineBuilderDetectHost(&jtmb));

	auto builder = LLVMOrcCreateLLJITBuilder();
	LLVMOrcLLJITBuilderSetJITTargetMachineBuilder(builder, jtmb);

	LLVMOrcLLJITRef jit;
	checkLLVMError(LLVMOrcCreateLLJIT(&jit, builder));
	return jit;
}

void destroyJIT(LLVMOrcLLJITRef jit) {
	checkLLVMError(LLVMOrcDisposeLLJIT(jit));
}

/**
 * The JIT takes ownership of the module.
 */
void addModule(LLVMOrcLLJITRef jit, LLVMOrcThreadSafeContextRef context,
               LLVMModuleRef dmodule) {
	auto m = LLVMOrcCreateNewThreadSafeModule(dmodule, context);
	auto dylib = LLVMOrcLLJITGetMainJITDylib(jit);
	checkLLVMError(LLVMOrcLLJITAddLLVMIRModule(jit, dylib, m));
}

/**
 * Returns whether the JIT lacks the symbol named after the value. Looking the
 * symbol up compiles it if the JIT has it.
 */
bool isMissing(LLVMOrcLLJITRef jit, LLVMValueRef value) {
	import std.string;
	size_t length;
	auto name = LLVMGetValueName2(value, &length)[0 .. length].toStringz();

	auto order = LLVMOrcCJITDylibSearchOrderElement(
		LLVMOrcLLJITGetMainJITDylib(jit),
		LLVMOrcJITDylibLookupFlags.MatchAllSymbols,
	);

	auto symbol =
		LLVMOrcCLookupSetElement(LLVMOrcLLJITMangleAndIntern(jit, name),
		                         LLVMOrcSymbolLookupFlags.WeaklyReferenced);

	static struct Result {
		bool done;
		bool found;
		LLVMErrorRef error;
	}

	static extern(C)
	void handle(LLVMErrorRef error, LLVMOrcCSymbolMapPairs pairs, size_t count,
	            void* context) {
		auto result = cast(Result*) context;
		*result = Result(true, count > 0, error);
	}

	Result result;
	LLVMOrcExecutionSessionLookup(
		LLVMOrcLLJITGetExecutionSession(jit), LLVMOrcLookupKind.Static, &order,
		1, &symbol, 1, &handle, &result);

	assert(result.done, "The lookup must complete before it returns!");
	checkLLVMError(result.error);
	return !result.found;
}

R runFunction(R)(LLVMOrcLLJITRef jit, const(char)[] name) {
	import std.string;
	LLVMOrcExecutorAddress address;
	checkLLVMError(LLVMOrcLLJITLookup(jit, &address, name.toStringz()));

	alias F = extern(C) R function();
	auto f = cast(F) address;
	return f();
}
