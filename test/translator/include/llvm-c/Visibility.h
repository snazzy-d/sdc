/* Macros only, so those including it import llvm.c.config instead. */

#ifndef LLVM_C_VISIBILITY_H
#define LLVM_C_VISIBILITY_H

#include "llvm/Config/llvm-config.h"

#if !defined(LLVM_ABI_GENERATING_ANNOTATIONS)
#if defined(LLVM_ENABLE_LLVM_C_EXPORT_ANNOTATIONS) &&                          \
    !defined(LLVM_BUILD_STATIC)
#if defined(_WIN32) && !defined(__MINGW32__)
#define LLVM_C_ABI __declspec(dllimport)
#elif defined(__has_attribute) && __has_attribute(visibility)
#define LLVM_C_ABI __attribute__((visibility("default")))
#endif
#endif
#if !defined(LLVM_C_ABI)
#define LLVM_C_ABI
#endif
#endif

#endif
