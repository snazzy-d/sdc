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

	private void runLLVMPasses() {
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

		runLLVMPasses();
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

	private auto createTestStub(Function f) {
		import d.llvm.global;
		auto globalGen = GlobalGen(pass, Mode.Eager);

		// Make sure the function we want to call is ready to go.
		auto callee = globalGen.declare(f);

		// Generate function's body. Warning: horrible hack.
		import d.llvm.local;
		auto lg = LocalGen(&globalGen);
		auto builder = lg.builder;

		auto funType = LLVMFunctionType(i64, null, 0, false);
		auto fun = LLVMAddFunction(dmodule, "__unittest", funType);

		// Personality function to handle exceptions.
		LLVMSetPersonalityFn(fun,
		                     globalGen.declare(pass.object.getPersonality()));

		auto callBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "call");
		auto thenBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "then");
		auto lpBB = LLVMAppendBasicBlockInContext(llvmCtx, fun, "lp");

		LLVMPositionBuilderAtEnd(builder, callBB);
		LLVMBuildInvoke2(builder, funType, callee, null, 0, thenBB, lpBB, "");

		LLVMPositionBuilderAtEnd(builder, thenBB);
		LLVMBuildRet(builder, LLVMConstInt(i64, 0, false));

		// Build the landing pad.
		LLVMTypeRef[2] lpTypes = [llvmPtr, i32];
		auto lpType = LLVMStructTypeInContext(llvmCtx, lpTypes.ptr,
		                                      lpTypes.length, false);

		LLVMPositionBuilderAtEnd(builder, lpBB);
		auto landingPad = LLVMBuildLandingPad(builder, lpType, null, 1, "");

		LLVMAddClause(landingPad, llvmNull);

		// We don't care about cleanup for now.
		LLVMBuildRet(builder, LLVMConstInt(i64, 1, false));

		return fun;
	}

	auto runUnittests(Module[] modules) {
		// We do all the code generation as a first pass so we
		// avoid JITing multiple variations of the same code.
		static struct Test {
			Function unit;
			LLVMValueRef stub;

			this(LLVMBackend b, Function t) {
				unit = t;
				stub = b.createTestStub(t);
			}
		}

		Test[] tests;
		foreach (m; modules) {
			foreach (t; m.tests) {
				import source.name;
				tests ~= Test(this, t);
			}
		}

		import d.llvm.global;
		GlobalGen(pass, Mode.Eager).finalize();

		runLLVMPasses();

		// Now that we generated the IR, we run the unittests.
		import d.llvm.engine;
		auto ee = createExecutionEngine(dmodule);
		scope(exit) destroyExecutionEngine(ee, dmodule);

		struct Result {
			import std.bitmanip;
			mixin(taggedClassRef!(
				// sdfmt off
				Function, "test",
				bool, "pass", 1,
				// sdfmt on
			));

			this(Function test, bool pass) {
				this.test = test;
				this.pass = pass;
			}
		}

		Result[] results;

		foreach (t; tests) {
			// Check the return value and report.
			// TODO: We need to make a specific report of the failure
			// if indeed there is failure.
			bool pass = !runFunction!ulong(ee, t.stub);
			results ~= Result(t.unit, pass);
		}

		return results;
	}
}
