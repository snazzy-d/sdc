/*===-- llvm-c/Enums.h - Enums and constants ---------------------*- C -*-===*/

module llvm.c.enums;


extern(C) nothrow:

enum LLVM_FIXTURE_VERSION = 3; /* A constant. */
enum LLVM_FIXTURE_MASK = 0xFFFFFFFFFFFFFFFFL;

/* Members lose their common prefix. */
enum LLVMOpcode {
  Ret = 1,         /**< Comments aligned in C */
  Switch = 2,      /**< stay aligned. */
  IndirectBr = 3,  /**< A comment
                        on two lines. */
}

/* Members lose the name of their enum. */
enum LLVMLinkage {
  External, /* Others can see it. */
  Internal, /* Only this module
               can see it. */
  Private,
}

/* Members that would start with a digit keep their names. */
enum LLVMWidth {
  LLVMWidth8Bits,
  LLVMWidth16Bits,
  Any,
}

/* Members keep their names in the bindings when they are another cut of the
   C name, here from when all members ended with CallConv. */
enum LLVMCallConv {
  C,
  Fast,
  GHC,
}

/* Anonymous enums keep their names. */
enum : uint {
  LLVMAttributeReturnIndex = 0U,
  LLVMAttributeFunctionIndex = -1,
}
