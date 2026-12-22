/*===-- llvm-c/Enums.h - Enums and constants ---------------------*- C -*-===*/

#ifndef LLVM_C_ENUMS_H
#define LLVM_C_ENUMS_H

#include "llvm-c/ExternC.h"

LLVM_C_EXTERN_C_BEGIN

#define LLVM_FIXTURE_VERSION 3 /* A constant. */
#define LLVM_FIXTURE_MASK 0xFFFFFFFFFFFFFFFFLL
#define LLVM_FIXTURE_MACRO(x) (x)

/* Members lose their common prefix. */
typedef enum {
  LLVMRetOpcode = 1,        /**< Comments aligned in C */
  LLVMSwitchOpcode = 2,     /**< stay aligned. */
  LLVMIndirectBrOpcode = 3  /**< A comment
                                 on two lines. */
} LLVMOpcode;

/* Members lose the name of their enum. */
enum LLVMLinkage {
  LLVMLinkageExternal, /* Others can see it. */
  LLVMLinkageInternal, /* Only this module
                          can see it. */
  LLVMLinkagePrivate
};

/* Members that would start with a digit keep their names. */
typedef enum {
  LLVMWidth8Bits,
  LLVMWidth16Bits,
  LLVMWidthAny
} LLVMWidth;

/* Members keep their names in the bindings when they are another cut of the
   C name, here from when all members ended with CallConv. */
typedef enum {
  LLVMCCallConv,
  LLVMFastCallConv,
  LLVMGHC
} LLVMCallConv;

/* Anonymous enums keep their names. */
enum {
  LLVMAttributeReturnIndex = 0U,
  LLVMAttributeFunctionIndex = -1,
};

LLVM_C_EXTERN_C_END

#endif
