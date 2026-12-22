/*===-- llvm-c/Types.h - Types for the fixture -------------------*- C -*-===*/

module llvm.c.types;

public import core.stdc.inttypes;
public import core.stdc.stdint;
public import core.sys.posix.sys.types;

extern(C) nothrow:

alias LLVMBool = int;

/** An opaque type, used through a pointer. */
struct __LLVMOpaqueContext {}
alias LLVMContextRef = __LLVMOpaqueContext*;

/** An opaque type, used as is. */
struct __LLVMOpaqueValue {}
alias LLVMValueRef = __LLVMOpaqueValue;

alias LLVMDiagnosticHandler = void function(LLVMContextRef C, void* Context,
                                            const(char)* Message);

alias LLVMHash = ulong;
