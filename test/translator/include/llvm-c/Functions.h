/*===-- llvm-c/Functions.h - Functions and structs ---------------*- C -*-===*/

#ifndef LLVM_C_FUNCTIONS_H
#define LLVM_C_FUNCTIONS_H

#include "llvm-c/Deprecated.h"
#include "llvm-c/Enums.h"
#include "llvm-c/ExternC.h"
#include "llvm-c/Types.h"
#include "llvm-c/Visibility.h"
#include <stddef.h>

LLVM_C_EXTERN_C_BEGIN

typedef struct {
  unsigned Line;   /* The line. */
  unsigned Column; /* The column, from 0. */
  const char *Name;
  unsigned long long Offsets[2]; /* Where it starts,
                                    and ends. */
} LLVMLocation;

struct LLVMOpaqueRange {
  LLVMLocation Start;
  LLVMLocation *End;
  char Padding[LLVM_FIXTURE_ALIGN];
  unsigned Versions[LLVM_FIXTURE_VERSION];
};

/** C long depends on the target. */
LLVM_C_ABI unsigned long LLVMHashValue(LLVMValueRef Val, long Seed);
LLVM_C_ABI long double LLVMGetDouble(LLVMValueRef Val);
LLVM_C_ABI long long LLVMGetSExt(LLVMValueRef Val, unsigned long long *N);

/** Parameters aligned on the paren stay so. */
LLVM_C_ABI LLVMValueRef LLVMBuildNamed(LLVMContextRef C, const char *Name,
                                       size_t Length, LLVMBool *Out);

/** Names that are D keywords are renamed, arrays become pointers. */
LLVM_C_ABI void LLVMSetModule(LLVMValueRef module, const char *const *Names,
                              LLVMValueRef Values[], unsigned in);

LLVM_C_ABI LLVM_ATTRIBUTE_C_DEPRECATED(
    LLVMContextRef LLVMGetGlobalContext(void),
    "Use of the global context is deprecated, create "
    "one using LLVMContextCreate instead");

LLVM_C_EXTERN_C_END

#endif
