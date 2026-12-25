module d.llvm.backend;

import d.llvm.codegen;
import d.llvm.error;

import d.ir.symbol;

import llvm.c.core;
import llvm.c.target;
import llvm.c.targetMachine;

final class LLVMBackend {
private:
	CodeGen pass;
	alias pass this;

	import d.llvm.config;
	LLVMConfig _config;

	LLVMTargetMachineRef _targetMachine;

	LLVMContextRef llvmContext;

	import d.llvm.type;
	TypeGenData typeGenData;

public:
	@property
	auto config() const {
		return _config;
	}

	@property
	auto targetMachine() {
		return _targetMachine;
	}

	import d.semantic.semantic;
	this(SemanticPass sema, LLVMConfig config, Module main) {
		this._config = config;

		import llvm.c.executionEngine;
		LLVMLinkInMCJIT();

		LLVMInitializeNativeTarget();
		LLVMInitializeNativeAsmPrinter();

		// Always use X86 intel syntax for now.
		import llvm.c.support;
		const char*[2] IntelSyntaxArgument = ["dummy", "-x86-asm-syntax=intel"];
		LLVMParseCommandLineOptions(2, IntelSyntaxArgument.ptr, null);

		version(linux) {
			enum Reloc = LLVMRelocMode.PIC;
		} else {
			enum Reloc = LLVMRelocMode.Default;
		}

		auto triple = LLVMGetDefaultTargetTriple();
		scope(exit) LLVMDisposeMessage(triple);

		LLVMTargetRef target;
		checkLLVMError(e => LLVMGetTargetFromTriple(triple, &target, e));

		auto cpu = LLVMGetHostCPUName();
		scope(exit) LLVMDisposeMessage(cpu);

		auto features = LLVMGetHostCPUFeatures();
		scope(exit) LLVMDisposeMessage(features);

		_targetMachine = LLVMCreateTargetMachine(
			target, triple, cpu, features, LLVMCodeGenOptLevel.Default, Reloc,
			LLVMCodeModel.Default);

		llvmContext = LLVMContextCreate();
		pass = new CodeGen(sema, llvmContext, &typeGenData, main, targetMachine,
		                   config.debugBuild);
	}

	~this() {
		// The module of the CodeGen lives in the context.
		destroy(pass);
		LLVMContextDispose(llvmContext);

		LLVMDisposeTargetMachine(_targetMachine);
	}

	/**
	 * Creates a CodeGen with a module of its own in llvmCtx. It must be
	 * destroyed before llvmCtx.
	 */
	auto createCodeGen(LLVMContextRef llvmCtx, TypeGenData* typeGenData) {
		return new CodeGen(pass, llvmCtx, typeGenData, targetMachine);
	}

	auto getEvaluator() {
		import d.llvm.evaluator;
		return new LLVMEvaluator(this);
	}

	auto getDataLayout() {
		import d.llvm.datalayout;
		return new LLVMDataLayout(pass);
	}

	void define(Function f) {
		import d.llvm.global;
		GlobalGen(pass).define(f);
	}

	void runLLVMPasses(LLVMModuleRef dmodule) {
		import llvm.c.transforms.passBuilder;
		auto opts = LLVMCreatePassBuilderOptions();
		scope(exit) LLVMDisposePassBuilderOptions(opts);

		char[12] passes = "default<O?>\0";
		passes[9] = cast(char) ('0' + config.optLevel);

		LLVMRunPasses(dmodule, passes.ptr, targetMachine, opts);
	}

	private void emitModules(Module[] modules) {
		foreach (m; modules) {
			import d.llvm.global;
			GlobalGen(pass).define(m);
		}

		runLLVMPasses(dmodule);
	}

	void emitObject(Module[] modules, string objFile) {
		emitModules(modules);

		import std.string;
		auto cobjFile = objFile.toStringz();

		checkLLVMError(e =>
			LLVMTargetMachineEmitToFile(targetMachine, dmodule, cobjFile,
			                            LLVMCodeGenFileType.Object, e));
	}

	void emitAsm(Module[] modules, string filename) {
		emitModules(modules);

		import std.string;
		auto cfilename = filename.toStringz();

		checkLLVMError(e =>
			LLVMTargetMachineEmitToFile(targetMachine, dmodule, cfilename,
			                            LLVMCodeGenFileType.Assembly, e));
	}

	void emitLLVMAsm(Module[] modules, string filename) {
		emitModules(modules);

		import std.string;
		auto cfilename = filename.toStringz();

		checkLLVMError(e => LLVMPrintModuleToFile(dmodule, cfilename, e));
	}

	void emitLLVMBitcode(Module[] modules, string filename) {
		emitModules(modules);

		import std.string;
		auto cfilename = filename.toStringz();

		import llvm.c.bitWriter;
		if (!LLVMWriteBitcodeToFile(dmodule, cfilename)) {
			return;
		}

		throw new Exception("Failed to output LLVM bitcode file.");
	}

	void link(string objFile, string executable) {
		import std.algorithm, std.array;
		auto params =
			config.linkerPaths.map!(path => " -L" ~ (cast(string) path)).join();

		import std.process;
		auto linkCommand = "gcc -o " ~ escapeShellFileName(executable) ~ " "
			~ escapeShellFileName(objFile) ~ params
			~ " -lsdrt -lphobos -lpthread -ldl";

		auto status = wait(spawnShell(linkCommand));
		if (status == 0) {
			return;
		}

		import std.format;
		throw new Exception(
			format!"Linker command failed with exit code %d."(status));
	}
}
