/*===-- llvm-c/Transforms/PassBuilder.h - Nested header ----------*- C -*-===*/

module llvm.c.transforms.passBuilder;

public import llvm.c.types;
public import llvm.c.config;

extern(C) nothrow:

LLVMBool LLVMRunPasses(LLVMValueRef M, const(char)* Passes);
