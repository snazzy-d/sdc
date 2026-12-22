/* A subset of the generated llvm/Config/llvm-config.h. */

#ifndef LLVM_CONFIG_H
#define LLVM_CONFIG_H

/* LLVM name for the native Target init function, if available */
#define LLVM_NATIVE_TARGET LLVMInitializeX86Target

/* LLVM name for the native TargetMCA init function, if available */
/* #undef LLVM_NATIVE_TARGETMCA */

/* Define if the LLVM C API is exported */
#define LLVM_ENABLE_LLVM_C_EXPORT_ANNOTATIONS

#endif
