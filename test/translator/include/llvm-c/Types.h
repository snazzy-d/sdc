/*===-- llvm-c/Types.h - Types for the fixture -------------------*- C -*-===*/

#ifndef LLVM_C_TYPES_H
#define LLVM_C_TYPES_H

#include "llvm-c/DataTypes.h"
#include "llvm-c/ExternC.h"

LLVM_C_EXTERN_C_BEGIN

typedef int LLVMBool;

/** An opaque type, used through a pointer. */
typedef struct LLVMOpaqueContext *LLVMContextRef;

/** An opaque type, used as is. */
typedef struct LLVMOpaqueValue LLVMValueRef;

typedef void (*LLVMDiagnosticHandler)(LLVMContextRef C, void *Context,
                                      const char *Message);

typedef uint64_t LLVMHash;

LLVM_C_EXTERN_C_END

#endif
