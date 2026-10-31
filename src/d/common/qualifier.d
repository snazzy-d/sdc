module d.common.qualifier;

enum Visibility {
	Private,
	Package,
	Protected,
	Public,
	Export,
}

enum Linkage {
	D,
	C,
	Cpp,
	Windows,
	System,
	Pascal,
	Java,
}

enum Storage {
	Local,
	Capture,
	Static,
	Enum,
}

@property
bool isGlobal(Storage s) {
	return s > Storage.Capture;
}

@property
bool isLocal(Storage s) {
	return !isGlobal(s);
}

unittest {
	with (Storage) {
		assert(Local.isGlobal == false);
		assert(Local.isLocal == true);
		assert(Capture.isGlobal == false);
		assert(Capture.isLocal == true);
		assert(Static.isGlobal == true);
		assert(Static.isLocal == false);
		assert(Enum.isGlobal == true);
		assert(Enum.isLocal == false);
	}
}

enum TypeQualifier {
	Mutable,
	Inout,
	Const,
	Shared,
	ConstShared,
	Immutable,
}

// XXX: operator overloading ?
auto add(TypeQualifier actual, TypeQualifier added) {
	if ((actual == TypeQualifier.Shared && added == TypeQualifier.Const)
		    || (added == TypeQualifier.Shared
			    && actual == TypeQualifier.Const)) {
		return TypeQualifier.ConstShared;
	}

	import std.algorithm;
	return max(actual, added);
}

unittest {
	import std.traits;
	foreach (q1; EnumMembers!TypeQualifier) {
		assert(TypeQualifier.Mutable.add(q1) == q1);
		assert(TypeQualifier.Immutable.add(q1) == TypeQualifier.Immutable);

		foreach (q2; EnumMembers!TypeQualifier) {
			assert(q1.add(q2) == q2.add(q1));
		}
	}

	with (TypeQualifier) {
		assert(Const.add(Immutable) == Immutable);
		assert(Const.add(Inout) == Const);
		assert(Const.add(Shared) == ConstShared);
		assert(Const.add(ConstShared) == ConstShared);

		assert(Immutable.add(Inout) == Immutable);
		assert(Immutable.add(Shared) == Immutable);
		assert(Immutable.add(ConstShared) == Immutable);

		// assert(Inout.add(Shared) == ConstShared);
		assert(Inout.add(ConstShared) == ConstShared);

		assert(Shared.add(ConstShared) == ConstShared);
	}
}

bool canConvert(TypeQualifier from, TypeQualifier to) {
	if (from == to) {
		return true;
	}

	final switch (to) with (TypeQualifier) {
		case Mutable, Inout, Shared, Immutable:
			// Some qualifier are not safely castable to.
			return false;

		case Const:
			return from == Mutable || from == Immutable || from == Inout;

		case ConstShared:
			return from == Shared || from == Immutable;
	}
}

/**
 * The qualifier both qualifiers convert to that keeps the most guarantees,
 * if there is one.
 */
bool getCommonQualifier(TypeQualifier q1, TypeQualifier q2,
                        out TypeQualifier common) {
	foreach (q; [q1, q2, TypeQualifier.Const, TypeQualifier.ConstShared]) {
		if (canConvert(q1, q) && canConvert(q2, q)) {
			common = q;
			return true;
		}
	}

	return false;
}

unittest {
	import std.traits;
	foreach (q1; EnumMembers!TypeQualifier) {
		foreach (q2; EnumMembers!TypeQualifier) {
			TypeQualifier c1, c2;
			assert(
				getCommonQualifier(q1, q2, c1) == getCommonQualifier(q2, q1, c2)
			);
			assert(c1 == c2);
		}
	}

	alias Q = TypeQualifier;
	TypeQualifier common;

	assert(getCommonQualifier(Q.Const, Q.Const, common) && common == Q.Const);
	assert(getCommonQualifier(Q.Mutable, Q.Const, common) && common == Q.Const);
	assert(
		getCommonQualifier(Q.Mutable, Q.Immutable, common) && common == Q.Const
	);
	assert(
		getCommonQualifier(Q.Inout, Q.Immutable, common) && common == Q.Const);
	assert(getCommonQualifier(Q.Shared, Q.ConstShared, common)
		&& common == Q.ConstShared);
	assert(getCommonQualifier(Q.Shared, Q.Immutable, common)
		&& common == Q.ConstShared);

	assert(!getCommonQualifier(Q.Mutable, Q.Shared, common));
	assert(!getCommonQualifier(Q.Const, Q.Shared, common));
	assert(!getCommonQualifier(Q.Const, Q.ConstShared, common));
}

/**
 * Whether something with this qualifier can be written to.
 */
bool isWritable(TypeQualifier q) {
	enum Mask = 1 << TypeQualifier.Mutable | 1 << TypeQualifier.Inout
		| 1 << TypeQualifier.Shared;
	return ((Mask >> q) & 0x01) != 0;
}

unittest {
	with (TypeQualifier) {
		assert(Mutable.isWritable());
		assert(Inout.isWritable());
		assert(!Const.isWritable());
		assert(Shared.isWritable());
		assert(!ConstShared.isWritable());
		assert(!Immutable.isWritable());
	}
}

/**
 * Whether something with this qualifier is accessed atomically.
 */
bool isShared(TypeQualifier q) {
	return q == TypeQualifier.Shared || q == TypeQualifier.ConstShared;
}

unittest {
	with (TypeQualifier) {
		assert(!Mutable.isShared());
		assert(!Inout.isShared());
		assert(!Const.isShared());
		assert(Shared.isShared());
		assert(ConstShared.isShared());
		assert(!Immutable.isShared());
	}
}

/**
 * Whether something qualified holder can refer to data qualified target. The
 * qualifier of the holder applies to everything it refers to, so the target
 * must already have it: immutable data can only refer to immutable data,
 * shared data to data that is shared or immutable, and const data to data
 * that is const or immutable.
 */
bool canRefer(TypeQualifier holder, TypeQualifier target) {
	return holder.add(target) == target;
}

unittest {
	alias Q = TypeQualifier;

	// Mutable data can refer to anything.
	foreach (t;
		[Q.Mutable, Q.Inout, Q.Const, Q.Shared, Q.ConstShared, Q.Immutable]
	) {
		assert(canRefer(Q.Mutable, t));
	}

	// Const data can only refer to data that is const or immutable.
	assert(canRefer(Q.Const, Q.Const));
	assert(canRefer(Q.Const, Q.ConstShared));
	assert(canRefer(Q.Const, Q.Immutable));
	assert(!canRefer(Q.Const, Q.Mutable));
	assert(!canRefer(Q.Const, Q.Inout));
	assert(!canRefer(Q.Const, Q.Shared));

	// Shared data can only refer to data that is shared or immutable.
	assert(canRefer(Q.Shared, Q.Shared));
	assert(canRefer(Q.Shared, Q.ConstShared));
	assert(canRefer(Q.Shared, Q.Immutable));
	assert(!canRefer(Q.Shared, Q.Mutable));
	assert(!canRefer(Q.Shared, Q.Const));

	// And const shared data to data that is const shared or immutable.
	assert(canRefer(Q.ConstShared, Q.ConstShared));
	assert(canRefer(Q.ConstShared, Q.Immutable));
	assert(!canRefer(Q.ConstShared, Q.Shared));
	assert(!canRefer(Q.ConstShared, Q.Const));
	assert(!canRefer(Q.ConstShared, Q.Mutable));

	// Immutable data can only refer to immutable data.
	assert(canRefer(Q.Immutable, Q.Immutable));
	assert(!canRefer(Q.Immutable, Q.Mutable));
	assert(!canRefer(Q.Immutable, Q.Const));
	assert(!canRefer(Q.Immutable, Q.Inout));
	assert(!canRefer(Q.Immutable, Q.Shared));
	assert(!canRefer(Q.Immutable, Q.ConstShared));

	// Inout can stand for immutable.
	assert(canRefer(Q.Inout, Q.Inout));
	assert(canRefer(Q.Inout, Q.Immutable));
	assert(!canRefer(Q.Inout, Q.Mutable));
}

enum ParamKind {
	/// Regular parameter. A slot on the stack will be allocated and value
	/// copied in it when calling the function.
	Regular,
	/// Final parameter. No slot on the stack is created for it, and the
	/// parameter cannot be written to, even when mutable.
	Final,
	/// Ref parameter. The address of the argument is passed instead of the
	/// argument itself and is used as if it was a regular slot on the stack.
	Ref,
}

struct StorageClass {
	import std.bitmanip;
	mixin(bitfields!(
		// sdfmt off
		TypeQualifier, "qualifier", 3,
		Linkage, "linkage", 3,
		bool, "hasLinkage", 1,
		Visibility, "visibility", 3,
		bool, "hasVisibility", 1,
		bool, "hasQualifier", 1,
		bool, "isRef", 1,
		bool, "isStatic", 1,
		bool, "isEnum", 1,
		bool, "isFinal", 1,
		bool, "isAbstract", 1,
		bool, "isDeprecated", 1,
		bool, "isNoThrow", 1,
		bool, "isOverride", 1,
		bool, "isPure", 1,
		bool, "isSynchronized", 1,
		bool, "isGshared", 1,
		bool, "isProperty", 1,
		bool, "isNoGC", 1,
		uint, "", 7,
		// sdfmt on
	));
}

@property
StorageClass defaultStorageClass() {
	StorageClass stcs;
	stcs.visibility = Visibility.Public;

	return stcs;
}
