/*===-- llvm-c/Target.h - Configuration dependent code -----------*- C -*-===*/

module llvm.c.target;

public import llvm.c.types;
public import llvm.c.config;

extern(C) nothrow:

/* Declare all of the target-initialization functions that are available. */
mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "void LLVMInitialize" ~ TargetName ~ "Target();"));

/** Initializes all the targets. */
static void LLVMInitializeAllTargets() {
  mixin(expandDef!("llvm/Config/Targets.def", "LLVM_TARGET")(TargetName => "LLVMInitialize" ~ TargetName ~ "Target();"));
}

/** Initializes the native target, if any. */
static LLVMBool LLVMInitializeNativeTarget() {
  static if (__traits(compiles, LLVM_NATIVE_TARGET)) {
    mixin(LLVM_NATIVE_TARGET ~ "();");
    return 0;
  } else {
    return 1;
  }
}

/** Initializes the native target MCA, if any. */
static LLVMBool LLVMInitializeNativeTargetMCA() {
  static if (!__traits(compiles, LLVM_NATIVE_TARGETMCA)) {
    return 1;
  } else {
    mixin(LLVM_NATIVE_TARGETMCA ~ "();");
    return 0;
  }
}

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
