module d.llvm.engine;

import llvm.c.core;
import llvm.c.executionEngine;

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
