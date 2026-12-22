#ifndef LLVM_C_DEPRECATED_H
#define LLVM_C_DEPRECATED_H

#ifndef __has_feature
# define __has_feature(x) 0
#endif

#if __has_feature(attribute_deprecated_with_message)
# define LLVM_ATTRIBUTE_C_DEPRECATED(decl, message) \
  decl __attribute__((deprecated(message)))
#else
# define LLVM_ATTRIBUTE_C_DEPRECATED(decl, message) \
  decl
#endif

#endif /* LLVM_C_DEPRECATED_H */
