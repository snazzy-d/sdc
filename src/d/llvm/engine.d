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
