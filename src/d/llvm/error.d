module d.llvm.error;

import llvm.c.core;

/**
 * Runs an LLVM operation that reports failure by returning true and
 * setting an error message, and throws that message if it fails.
 */
void checkLLVMError(scope LLVMBool delegate(char** error) dg) {
	char* error;
	if (!dg(&error)) {
		return;
	}

	scope(exit) LLVMDisposeMessage(error);

	import core.stdc.string;
	throw new Exception(error[0 .. strlen(error)].idup);
}
