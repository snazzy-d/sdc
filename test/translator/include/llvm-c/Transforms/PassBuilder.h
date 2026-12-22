/*===-- llvm-c/Transforms/PassBuilder.h - Nested header ----------*- C -*-===*/

#ifndef LLVM_C_TRANSFORMS_PASSBUILDER_H
#define LLVM_C_TRANSFORMS_PASSBUILDER_H

#include "llvm-c/ExternC.h"
#include "llvm-c/Types.h"
#include "llvm-c/Visibility.h"

LLVM_C_EXTERN_C_BEGIN

LLVM_C_ABI LLVMBool LLVMRunPasses(LLVMValueRef M, const char *Passes);

LLVM_C_EXTERN_C_END

#endif
