/*===-- llvm-c/Functions.h - Functions and structs ---------------*- C -*-===*/

module llvm.c.functions;

public import llvm.c.enums;
public import llvm.c.types;
public import llvm.c.config;
public import core.stdc.stddef;
public import core.stdc.config;

extern(C) nothrow:

struct LLVMLocation {
  uint Line;   /* The line. */
  uint Column; /* The column, from 0. */
  const(char)* Name;
  ulong[2] Offsets; /* Where it starts,
                       and ends. */
}

struct LLVMOpaqueRange {
  LLVMLocation Start;
  LLVMLocation* End;
  char[8] Padding;
  uint[LLVM_FIXTURE_VERSION] Versions;
}

/** C long depends on the target. */
c_ulong LLVMHashValue(LLVMValueRef Val, c_long Seed);
c_long_double LLVMGetDouble(LLVMValueRef Val);
long LLVMGetSExt(LLVMValueRef Val, ulong* N);

/** Parameters aligned on the paren stay so. */
LLVMValueRef LLVMBuildNamed(LLVMContextRef C, const(char)* Name,
                            size_t Length, LLVMBool* Out);

/** Names that are D keywords are renamed, arrays become pointers. */
void LLVMSetModule(LLVMValueRef module_, const(char*)* Names,
                   LLVMValueRef* Values, uint in_);

deprecated("Use of the global context is deprecated, create one using LLVMContextCreate instead")
LLVMContextRef LLVMGetGlobalContext();
