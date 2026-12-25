module d.llvm.codegen;

import d.ir.expression;
import d.ir.symbol;
import d.ir.type;

import util.visitor;

import llvm.c.analysis;
import llvm.c.core;
import llvm.c.targetMachine;

// Conflict with Interface in object.di
alias Interface = d.ir.symbol.Interface;

/**
 * FIXME: This part of the backend's structure is wrong.
 *        Most of the CodeGen related state is in GlobalGen,
 *        When it should be in there. In turn, GlobalGen should contain
 *        no state such as it can be insteaciate on the fly using a Codegen
 *        object.
 *        In turn, other parts of the backend, such as LocalGen should
 *        reference CodeGen instead of GlobalGen.
 *        In addition, the LLVMBackend object should not pre-instanciate
 *        a GlobalGen object as this can now be done lazily.
 */
final class CodeGen {
	import source.context;
	Context context;

	import d.semantic.scheduler;
	Scheduler scheduler;

	import d.object;
	ObjectReference object;

	LLVMContextRef llvmCtx;
	LLVMModuleRef dmodule;

	LLVMTypeRef llvmPtr;
	LLVMTypeRef llvmSlice;
	LLVMValueRef llvmNull;
	LLVMTypeRef llvmVoid;

	LLVMTypeRef i1;
	LLVMTypeRef i8;
	LLVMTypeRef i16;
	LLVMTypeRef i32;
	LLVMTypeRef i64;
	LLVMTypeRef i128;

	LLVMTargetDataRef targetData;

	import d.llvm.type;
	TypeGenData* typeGenData;

	import d.llvm.global;
	GlobalData globalData;

	import d.llvm.local;
	LocalData localData;

	import d.llvm.constant;
	ConstantData constantData;

	import d.llvm.runtime;
	RuntimeData runtimeData;

	LLVMValueRef unlikelyBranch;
	uint profKindID;

	LLVMAttributeRef noReturn;
	LLVMAttributeRef noAlias;
	LLVMAttributeRef noUnwind;
	LLVMAttributeRef framePointer;

	import d.llvm.debuginfo;
	DebugInfoData debugInfoData;

	private this(
		Context context,
		Scheduler scheduler,
		ObjectReference object,
		LLVMContextRef llvmCtx,
		TypeGenData* typeGenData,
		LLVMTargetMachineRef targetMachine,
	) {
		this.context = context;
		this.scheduler = scheduler;
		this.object = object;

		this.llvmCtx = llvmCtx;
		this.typeGenData = typeGenData;

		llvmPtr = LLVMPointerTypeInContext(llvmCtx, 0);
		llvmNull = LLVMConstNull(llvmPtr);
		llvmVoid = LLVMVoidTypeInContext(llvmCtx);

		i1 = LLVMInt1TypeInContext(llvmCtx);
		i8 = LLVMInt8TypeInContext(llvmCtx);
		i16 = LLVMInt16TypeInContext(llvmCtx);
		i32 = LLVMInt32TypeInContext(llvmCtx);
		i64 = LLVMInt64TypeInContext(llvmCtx);
		i128 = LLVMInt128TypeInContext(llvmCtx);

		LLVMTypeRef[2] sliceElements = [i64, llvmPtr];
		llvmSlice = LLVMStructTypeInContext(llvmCtx, sliceElements.ptr,
		                                    sliceElements.length, false);

		dmodule = LLVMModuleCreateWithNameInContext("", llvmCtx);

		targetData = LLVMCreateTargetDataLayout(targetMachine);
		LLVMSetModuleDataLayout(dmodule, targetData);

		auto triple = LLVMGetTargetMachineTriple(targetMachine);
		scope(exit) LLVMDisposeMessage(triple);
		LLVMSetTarget(dmodule, triple);

		const branch_weights = "branch_weights";
		LLVMMetadataRef[3] branch_metadata = [
			LLVMMDStringInContext2(llvmCtx, branch_weights.ptr,
			                       branch_weights.length),
			LLVMValueAsMetadata(LLVMConstInt(i32, 2000, false)),
			LLVMValueAsMetadata(LLVMConstInt(i32, 0, false)),
		];

		auto unlikelyNode = LLVMMDNodeInContext2(llvmCtx, branch_metadata.ptr,
		                                         branch_metadata.length);
		unlikelyBranch = LLVMMetadataAsValue(llvmCtx, unlikelyNode);

		const prof = "prof";
		profKindID = LLVMGetMDKindIDInContext(llvmCtx, prof.ptr, prof.length);

		noReturn = getAttribute("noreturn");
		noAlias = getAttribute("noalias");
		noUnwind = getAttribute("nounwind");
		framePointer = getAttribute("frame-pointer", "non-leaf");
	}

	import d.semantic.semantic;

	this(SemanticPass sema, LLVMContextRef llvmCtx, TypeGenData* typeGenData,
	     Module main, LLVMTargetMachineRef targetMachine, bool debugBuild) {
		this(sema.context, sema.scheduler, sema.object, llvmCtx, typeGenData,
		     targetMachine);

		auto floc = main.location.getFullLocation(context);
		auto dloc = floc.start.getDebugLocation();
		auto name = dloc.filename.toString(context);
		LLVMSetModuleIdentifier(dmodule, name.ptr, name.length);
		LLVMSetSourceFileName(dmodule, name.ptr, name.length);

		if (debugBuild) {
			debugInfoData.create(dmodule, context, dloc);
		}
	}

	this(CodeGen parent, LLVMContextRef llvmCtx, TypeGenData* typeGenData,
	     LLVMTargetMachineRef targetMachine) {
		this(parent.context, parent.scheduler, parent.object, llvmCtx,
		     typeGenData, targetMachine);
	}

	~this() {
		debugInfoData.dispose();

		LLVMDisposeModule(dmodule);
		LLVMDisposeTargetData(targetData);
	}

	LLVMModuleRef releaseModule() {
		scope(exit) dmodule = null;
		return dmodule;
	}

	auto getAttribute(string name, ulong value = 0) {
		auto id = LLVMGetEnumAttributeKindForName(name.ptr, name.length);
		return LLVMCreateEnumAttribute(llvmCtx, id, value);
	}

	auto getAttribute(string name, string value)
			in(name.length < uint.max, "Name is too long!")
			in(value.length < uint.max, "Value is too long!") {
		return LLVMCreateStringAttribute(
			llvmCtx, name.ptr, cast(uint) name.length, value.ptr,
			cast(uint) value.length);
	}
}
