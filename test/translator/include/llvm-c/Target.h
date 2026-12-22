/*===-- llvm-c/Target.h - Configuration dependent code -----------*- C -*-===*/

#ifndef LLVM_C_TARGET_H
#define LLVM_C_TARGET_H

#include "llvm-c/ExternC.h"
#include "llvm-c/Types.h"
#include "llvm-c/Visibility.h"
#include "llvm/Config/llvm-config.h"

LLVM_C_EXTERN_C_BEGIN

/* Declare all of the target-initialization functions that are available. */
#define LLVM_TARGET(TargetName)                                                \
  LLVM_C_ABI void LLVMInitialize##TargetName##Target(void);
#include "llvm/Config/Targets.def"
#undef LLVM_TARGET  /* Explicit undef to make SWIG happier */

/** Initializes all the targets. */
static inline void LLVMInitializeAllTargets(void) {
#define LLVM_TARGET(TargetName) LLVMInitialize##TargetName##Target();
#include "llvm/Config/Targets.def"
#undef LLVM_TARGET  /* Explicit undef to make SWIG happier */
}

/** Initializes the native target, if any. */
static inline LLVMBool LLVMInitializeNativeTarget(void) {
#ifdef LLVM_NATIVE_TARGET
  LLVM_NATIVE_TARGET();
  return 0;
#else
  return 1;
#endif
}

/** Initializes the native target MCA, if any. */
static inline LLVMBool LLVMInitializeNativeTargetMCA(void) {
#ifndef LLVM_NATIVE_TARGETMCA
  return 1;
#else
  LLVM_NATIVE_TARGETMCA();
  return 0;
#endif
}

LLVM_C_EXTERN_C_END

#endif
