/*===-- llvm-c/Transforms/PassBuilder.h - Nested header ----------*- C -*-===*/

#ifndef LLVM_C_TRANSFORMS_PASSBUILDER_H
#define LLVM_C_TRANSFORMS_PASSBUILDER_H

#include "llvm-c/ExternC.h"
#include "llvm-c/Types.h"
#include "llvm-c/Visibility.h"

LLVM_C_EXTERN_C_BEGIN

/* Comments in declarations are left as is. */
LLVM_C_ABI LLVMBool LLVMRunPasses(LLVMValueRef M, unsigned Level /* 0 to 3 */,
                                  const char *Passes /* Comma separated */);

LLVM_C_EXTERN_C_END

#endif
