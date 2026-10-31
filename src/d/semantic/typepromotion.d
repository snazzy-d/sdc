module d.semantic.typepromotion;

import d.semantic.semantic;

import d.ir.symbol;
import d.ir.type;

import source.location;

import source.exception;

// Conflict with Interface in object.di
alias Interface = d.ir.symbol.Interface;

Type getPromotedType(SemanticPass pass, Location location, Type t1, Type t2) {
	return TypePromoter(pass, location, t1).visit(t2);
}

// XXX: type promotion and finding common type are mixed up in there.
// This need to be split.
struct TypePromoter {
	// XXX: Used only to get to super class, should probably go away.
	private SemanticPass pass;
	alias pass this;

	private Location location;

	Type t1;

	this(SemanticPass pass, Location location, Type t1) {
		this.pass = pass;
		this.location = location;

		this.t1 = t1.getCanonical();
	}

	Type visit(Type t) {
		auto c = t.getCanonical();
		if (c.kind == TypeKind.Class && t1.kind == TypeKind.Class) {
			return promoteClass(c);
		}

		if (c.kind == TypeKind.Struct && t1.kind == TypeKind.Struct) {
			return promoteStruct(c);
		}

		return t.accept(this);
	}

	/**
	 * A struct can only be promoted to itself, with a qualifier both convert
	 * to. A copy that refers to nothing converts to any qualifier.
	 */
	private Type promoteStruct(Type t) {
		auto s = t.dstruct;
		if (s is t1.dstruct) {
			TypeQualifier q;
			if (getCommonQualifier(t1.qualifier, t.qualifier, q)) {
				return Type.get(s).qualify(q);
			}

			scheduler.require(s, Step.Signed);
			if (!s.hasIndirection) {
				return Type.get(s);
			}
		}

		import std.format;
		return getError(
			t,
			location,
			format!"Incompatible struct type %s and %s."(t.toString(context),
			                                             t1.toString(context))
		).type;
	}

	/**
	 * Both are seen as their common super class, which must keep the
	 * guarantees of both, so its qualifier is one they both convert to.
	 */
	private Type promoteClass(Type t) {
		TypeQualifier q;
		if (getCommonQualifier(t1.qualifier, t.qualifier, q)) {
			return getCommonClass(t.dclass, t1.dclass).qualify(q);
		}

		import std.format;
		return getError(
			t,
			location,
			format!"Can't coerce %s to %s."(t.toString(context),
			                                t1.toString(context))
		).type;
	}

	Type visit(BuiltinType bt) {
		auto t = t1.getCanonicalAndPeelEnum();

		if (bt == BuiltinType.Null) {
			if (t.kind == TypeKind.Pointer || t.kind == TypeKind.Class) {
				return t;
			}

			if (t.kind == TypeKind.Function
				    && t.asFunctionType().contexts.length == 0) {
				return t;
			}
		}

		if (t.kind == TypeKind.Builtin) {
			return Type.get(promoteBuiltin(bt, t.builtin));
		}

		import std.format;
		return getError(
			t, location,
			format!"Can't coerce %s to %s."(bt, t1.toString(context))).type;
	}

	Type visitPointerOf(Type t) {
		if (t1.kind == TypeKind.Builtin && t1.builtin == BuiltinType.Null) {
			return t.getPointer();
		}

		if (t1.kind != TypeKind.Pointer) {
			assert(0, "Not Implemented.");
		}

		auto e = t1.element;
		if (t.getCanonical().unqual() == e.getCanonical().unqual()) {
			if (canConvert(e.qualifier, t.qualifier)) {
				return t.getPointer();
			}

			if (canConvert(t.qualifier, e.qualifier)) {
				return e.getPointer();
			}
		}

		assert(0, "Not Implemented: use caster.");
	}

	Type visitSliceOf(Type t) {
		assert(0, "Not Implemented.");
	}

	Type visitArrayOf(uint size, Type t) {
		assert(0, "Not Implemented.");
	}

	Type visit(Struct s) {
		auto t = t1.getCanonicalAndPeelEnum();
		assert(t.kind != TypeKind.Struct, "Structs are promoted as types.");

		import std.format;
		return getError(
			t,
			location,
			format!"Incompatible struct type %s and %s."(
				s.name.toString(context), t1.toString(context)),
		).type;
	}

	Type visit(Class c) {
		auto t = t1.getCanonicalAndPeelEnum();
		if (t.kind == TypeKind.Builtin && t.builtin == BuiltinType.Null) {
			return Type.get(c);
		}

		assert(t.kind != TypeKind.Class, "Classes are promoted as types.");
		assert(0, "Not Implemented.");
	}

	private Type getCommonClass(Class c, Class r) {
		// Find a common super-class.
		scheduler.require(c, Step.Signed);
		auto cp = c.primaries;

		scheduler.require(r, Step.Signed);
		auto rp = r.primaries;

		import std.algorithm;
		auto i = min(cp.length, rp.length);
		while (i-- > 0) {
			if (cp[i] is rp[i]) {
				return Type.get(cp[i]);
			}
		}

		// We did not find a common ancestor, fallback on object.
		return Type.get(pass.object.getObject());
	}

	Type visit(Enum e) {
		return visit(e.type);
	}

	Type visit(TypeAlias a) {
		return visit(a.type);
	}

	Type visit(Interface i) {
		assert(0, "Not Implemented.");
	}

	Type visit(Union u) {
		assert(0, "Not Implemented.");
	}

	Type visit(Function f) {
		assert(0, "Not Implemented.");
	}

	Type visit(Type[] splat) {
		assert(0, "Not Implemented.");
	}

	Type visit(FunctionType f) {
		assert(0, "Not Implemented.");
	}

	Type visit(Pattern p) {
		assert(0, "Not implemented.");
	}

	import d.ir.error;
	Type visit(CompileError e) {
		return e.type;
	}
}

private:

BuiltinType getBuiltinBase(BuiltinType t) {
	if (t == BuiltinType.Bool) {
		return BuiltinType.Int;
	}

	if (isChar(t)) {
		return integralOfChar(t);
	}

	return t;
}

BuiltinType promoteBuiltin(BuiltinType t1, BuiltinType t2) {
	t1 = getBuiltinBase(t1);
	t2 = getBuiltinBase(t2);

	if (isIntegral(t1) && isIntegral(t2)) {
		import std.algorithm;
		return max(t1, t2, BuiltinType.Int);
	}

	assert(0, "Not implemented.");
}

unittest {
	with (BuiltinType) {
		foreach (t1; [Bool, Char, Wchar, Byte, Ubyte, Short, Ushort, Int]) {
			foreach (t2; [Bool, Char, Wchar, Byte, Ubyte, Short, Ushort, Int]) {
				assert(promoteBuiltin(t1, t2) == Int);
			}
		}

		foreach (t1;
			[Bool, Char, Wchar, Dchar, Byte, Ubyte, Short, Ushort, Int, Uint]
		) {
			foreach (t2; [Dchar, Uint]) {
				assert(promoteBuiltin(t1, t2) == Uint);
				assert(promoteBuiltin(t2, t1) == Uint);
			}
		}

		foreach (t; [Bool, Char, Wchar, Dchar, Byte, Ubyte, Short, Ushort, Int,
		             Uint, Long]) {
			assert(promoteBuiltin(t, Long) == Long);
			assert(promoteBuiltin(Long, t) == Long);
		}

		foreach (t; [Bool, Char, Wchar, Dchar, Byte, Ubyte, Short, Ushort, Int,
		             Uint, Long, Ulong]) {
			assert(promoteBuiltin(t, Ulong) == Ulong);
			assert(promoteBuiltin(Ulong, t) == Ulong);
		}

		foreach (t; [Bool, Char, Wchar, Dchar, Byte, Ubyte, Short, Ushort, Int,
		             Uint, Long, Ulong, Cent]) {
			assert(promoteBuiltin(t, Cent) == Cent);
			assert(promoteBuiltin(Cent, t) == Cent);
		}

		foreach (t; [Bool, Char, Wchar, Dchar, Byte, Ubyte, Short, Ushort, Int,
		             Uint, Long, Ulong, Cent, Ucent]) {
			assert(promoteBuiltin(t, Ucent) == Ucent);
			assert(promoteBuiltin(Ucent, t) == Ucent);
		}
	}
}
