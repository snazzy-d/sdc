/*===-- llvm-c/Target.h - Target Lib C Iface --------------------*- C++ -*-===*/
/*                                                                            */
/* Part of the LLVM Project, under the Apache License v2.0 with LLVM          */
/* Exceptions.                                                                */
/* See https://llvm.org/LICENSE.txt for license information.                  */
/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception                    */
/*                                                                            */
/*===----------------------------------------------------------------------===*/
/*                                                                            */
/* This header declares the C interface to libLLVMTarget.a, which             */
/* implements target information.                                             */
/*                                                                            */
/* Many exotic languages can interoperate with C code but have a harder time  */
/* with C++ due to name mangling. So in addition to C, this interface enables */
/* tools written in such languages.                                           */
/*                                                                            */
/*===----------------------------------------------------------------------===*/

module llvm.c.target;

public import llvm.c.types;
public import llvm.c.config;

extern(C) nothrow:

/**
 * @defgroup LLVMCTarget Target information
 * @ingroup LLVMC
 *
 * @{
 */

enum LLVMByteOrdering { BigEndian, LittleEndian }

struct __LLVMOpaqueTargetData {}
alias LLVMTargetDataRef = __LLVMOpaqueTargetData*;
struct __LLVMOpaqueTargetLibraryInfotData {}
alias LLVMTargetLibraryInfoRef = __LLVMOpaqueTargetLibraryInfotData*;

/* Declare all of the target-initialization functions that are available. */
mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "void LLVMInitialize" ~ TargetName ~ "TargetInfo();"));

mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "void LLVMInitialize" ~ TargetName ~ "Target();"));

mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "void LLVMInitialize" ~ TargetName ~ "TargetMC();"));

/* Declare all of the available assembly printer initialization functions. */
mixin(expandDef!("llvm/Config/AsmPrinters.def", "LLVM_ASM_PRINTER")(TargetName => "void LLVMInitialize" ~ TargetName ~ "AsmPrinter();"));

/* Declare all of the available assembly parser initialization functions. */
mixin(expandDef!("llvm/Config/AsmParsers.def", "LLVM_ASM_PARSER")(TargetName => "void LLVMInitialize" ~ TargetName ~ "AsmParser();"));

/* Declare all of the available disassembler initialization functions. */
mixin(expandDef!("llvm/Config/Disassemblers.def", "LLVM_DISASSEMBLER")(TargetName => "void LLVMInitialize" ~ TargetName ~ "Disassembler();"));

/** LLVMInitializeAllTargetInfos - The main program should call this function if
    it wants access to all available targets that LLVM is configured to
    support. */
static void LLVMInitializeAllTargetInfos() {
  mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "LLVMInitialize" ~ TargetName ~ "TargetInfo();"));
}

/** LLVMInitializeAllTargets - The main program should call this function if it
    wants to link in all available targets that LLVM is configured to
    support. */
static void LLVMInitializeAllTargets() {
  mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "LLVMInitialize" ~ TargetName ~ "Target();"));
}

/** LLVMInitializeAllTargetMCs - The main program should call this function if
    it wants access to all available target MC that LLVM is configured to
    support. */
static void LLVMInitializeAllTargetMCs() {
  mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "LLVMInitialize" ~ TargetName ~ "TargetMC();"));
}

/** LLVMInitializeAllAsmPrinters - The main program should call this function if
    it wants all asm printers that LLVM is configured to support, to make them
    available via the TargetRegistry. */
static void LLVMInitializeAllAsmPrinters() {
  mixin(expandDef!("llvm/Config/AsmPrinters.def", "LLVM_ASM_PRINTER")(TargetName => "LLVMInitialize" ~ TargetName ~ "AsmPrinter();"));
}

/** LLVMInitializeAllAsmParsers - The main program should call this function if
    it wants all asm parsers that LLVM is configured to support, to make them
    available via the TargetRegistry. */
static void LLVMInitializeAllAsmParsers() {
  mixin(expandDef!("llvm/Config/AsmParsers.def", "LLVM_ASM_PARSER")(TargetName => "LLVMInitialize" ~ TargetName ~ "AsmParser();"));
}

/** LLVMInitializeAllDisassemblers - The main program should call this function
    if it wants all disassemblers that LLVM is configured to support, to make
    them available via the TargetRegistry. */
static void LLVMInitializeAllDisassemblers() {
  mixin(expandDef!("llvm/Config/Disassemblers.def", "LLVM_DISASSEMBLER")(TargetName => "LLVMInitialize" ~ TargetName ~ "Disassembler();"));
}

/** LLVMInitializeNativeTarget - The main program should call this function to
    initialize the native target corresponding to the host.  This is useful
    for JIT applications to ensure that the target gets linked in correctly. */
static LLVMBool LLVMInitializeNativeTarget() {
  /* If we have a native target, initialize it to ensure it is linked in. */
  static if (__traits(compiles, LLVM_NATIVE_TARGET)) {
    mixin(LLVM_NATIVE_TARGETINFO ~ "();");
    mixin(LLVM_NATIVE_TARGET ~ "();");
    mixin(LLVM_NATIVE_TARGETMC ~ "();");
    return 0;
  } else {
    return 1;
  }
}

/** LLVMInitializeNativeTargetAsmParser - The main program should call this
    function to initialize the parser for the native target corresponding to the
    host. */
static LLVMBool LLVMInitializeNativeAsmParser() {
  static if (__traits(compiles, LLVM_NATIVE_ASMPARSER)) {
    mixin(LLVM_NATIVE_ASMPARSER ~ "();");
    return 0;
  } else {
    return 1;
  }
}

/** LLVMInitializeNativeTargetAsmPrinter - The main program should call this
    function to initialize the printer for the native target corresponding to
    the host. */
static LLVMBool LLVMInitializeNativeAsmPrinter() {
  static if (__traits(compiles, LLVM_NATIVE_ASMPRINTER)) {
    mixin(LLVM_NATIVE_ASMPRINTER ~ "();");
    return 0;
  } else {
    return 1;
  }
}

/** LLVMInitializeNativeTargetDisassembler - The main program should call this
    function to initialize the disassembler for the native target corresponding
    to the host. */
static LLVMBool LLVMInitializeNativeDisassembler() {
  static if (__traits(compiles, LLVM_NATIVE_DISASSEMBLER)) {
    mixin(LLVM_NATIVE_DISASSEMBLER ~ "();");
    return 0;
  } else {
    return 1;
  }
}

/*===-- Target Data -------------------------------------------------------===*/

/**
 * Obtain the data layout for a module.
 *
 * @see Module::getDataLayout()
 */
LLVMTargetDataRef LLVMGetModuleDataLayout(LLVMModuleRef M);

/**
 * Set the data layout for a module.
 *
 * @see Module::setDataLayout()
 */
void LLVMSetModuleDataLayout(LLVMModuleRef M, LLVMTargetDataRef DL);

/** Creates target data from a target layout string.
    See the constructor llvm::DataLayout::DataLayout. */
LLVMTargetDataRef LLVMCreateTargetData(const(char)* StringRep);

/** Deallocates a TargetData.
    See the destructor llvm::DataLayout::~DataLayout. */
void LLVMDisposeTargetData(LLVMTargetDataRef TD);

/** Adds target library information to a pass manager. This does not take
    ownership of the target library info.
    See the method llvm::PassManagerBase::add. */
void LLVMAddTargetLibraryInfo(LLVMTargetLibraryInfoRef TLI,
                              LLVMPassManagerRef PM);

/** Converts target data to a target layout string. The string must be disposed
    with LLVMDisposeMessage.
    See the constructor llvm::DataLayout::DataLayout. */
char* LLVMCopyStringRepOfTargetData(LLVMTargetDataRef TD);

/** Returns the byte order of a target, either LLVMBigEndian or
    LLVMLittleEndian.
    See the method llvm::DataLayout::isLittleEndian. */
LLVMByteOrdering LLVMByteOrder(LLVMTargetDataRef TD);

/** Returns the pointer size in bytes for a target.
    See the method llvm::DataLayout::getPointerSize. */
uint LLVMPointerSize(LLVMTargetDataRef TD);

/** Returns the pointer size in bytes for a target for a specified
    address space.
    See the method llvm::DataLayout::getPointerSize. */
uint LLVMPointerSizeForAS(LLVMTargetDataRef TD, uint AS);

/** Returns the integer type that is the same size as a pointer on a target.
    See the method llvm::DataLayout::getIntPtrType. */
deprecated("Use of the global context is deprecated, use LLVMIntPtrTypeInContext instead")
LLVMTypeRef LLVMIntPtrType(LLVMTargetDataRef TD);

/** Returns the integer type that is the same size as a pointer on a target.
    This version allows the address space to be specified.
    See the method llvm::DataLayout::getIntPtrType. */
deprecated("Use of the global context is deprecated, use LLVMIntPtrTypeForASInContext instead")
LLVMTypeRef LLVMIntPtrTypeForAS(LLVMTargetDataRef TD, uint AS);

/** Returns the integer type that is the same size as a pointer on a target.
    See the method llvm::DataLayout::getIntPtrType. */
LLVMTypeRef LLVMIntPtrTypeInContext(LLVMContextRef C,
                                    LLVMTargetDataRef TD);

/** Returns the integer type that is the same size as a pointer on a target.
    This version allows the address space to be specified.
    See the method llvm::DataLayout::getIntPtrType. */
LLVMTypeRef LLVMIntPtrTypeForASInContext(LLVMContextRef C,
                                         LLVMTargetDataRef TD,
                                         uint AS);

/** Computes the size of a type in bits for a target.
    See the method llvm::DataLayout::getTypeSizeInBits. */
ulong LLVMSizeOfTypeInBits(LLVMTargetDataRef TD,
                           LLVMTypeRef Ty);

/** Computes the storage size of a type in bytes for a target.
    See the method llvm::DataLayout::getTypeStoreSize. */
ulong LLVMStoreSizeOfType(LLVMTargetDataRef TD,
                          LLVMTypeRef Ty);

/** Computes the ABI size of a type in bytes for a target.
    See the method llvm::DataLayout::getTypeAllocSize. */
ulong LLVMABISizeOfType(LLVMTargetDataRef TD,
                        LLVMTypeRef Ty);

/** Computes the ABI alignment of a type in bytes for a target.
    See the method llvm::DataLayout::getTypeABISize. */
uint LLVMABIAlignmentOfType(LLVMTargetDataRef TD,
                            LLVMTypeRef Ty);

/** Computes the call frame alignment of a type in bytes for a target.
    See the method llvm::DataLayout::getTypeABISize. */
uint LLVMCallFrameAlignmentOfType(LLVMTargetDataRef TD,
                                  LLVMTypeRef Ty);

/** Computes the preferred alignment of a type in bytes for a target.
    See the method llvm::DataLayout::getTypeABISize. */
uint LLVMPreferredAlignmentOfType(LLVMTargetDataRef TD,
                                  LLVMTypeRef Ty);

/** Computes the preferred alignment of a global variable in bytes for a target.
    See the method llvm::DataLayout::getPreferredAlignment. */
uint LLVMPreferredAlignmentOfGlobal(LLVMTargetDataRef TD,
                                    LLVMValueRef GlobalVar);

/** Computes the structure element that contains the byte offset for a target.
    See the method llvm::StructLayout::getElementContainingOffset. */
uint LLVMElementAtOffset(LLVMTargetDataRef TD,
                         LLVMTypeRef StructTy,
                         ulong Offset);

/** Computes the byte offset of the indexed struct element for a target.
    See the method llvm::StructLayout::getElementContainingOffset. */
ulong LLVMOffsetOfElement(LLVMTargetDataRef TD,
                          LLVMTypeRef StructTy,
                          uint Element);

/**
 * @}
 */

private extern(D) string expandDef(string Path, string Macro)(
  string delegate(string) nothrow expand,
) {
  enum Def = import(Path);
  enum Start = Macro ~ "(";

  string ret;
  size_t start = 0;
  foreach (i, c; Def) {
    if (c != '\n') {
      continue;
    }

    auto line = Def[start .. i];
    start = i + 1;
    if (line.length > Start.length && line[0 .. Start.length] == Start
        && line[$ - 1] == ')') {
      ret ~= expand(line[Start.length .. $ - 1]) ~ "\n";
    }
  }

  return ret;
}
