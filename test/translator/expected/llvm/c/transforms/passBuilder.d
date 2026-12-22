/*===-- llvm-c/Transforms/PassBuilder.h - Nested header ----------*- C -*-===*/

module llvm.c.transforms.passBuilder;

public import llvm.c.types;
public import llvm.c.config;

extern(C) nothrow:

/* Comments in declarations are left as is. */
LLVMBool LLVMRunPasses(LLVMValueRef M, uint Level /* 0 to 3 */,
                       const(char)* Passes /* Comma separated */);
