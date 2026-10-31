union F1 {
	float f;
	uint i;
}

union F2 {
	float f;
	uint[2] i;
}

unittest union_init {
	F1 f1;
	assert(f1.i == 0x7fc00000);

	F2 f2;
	assert(f2.i[0] == 0x7fc00000);
	assert(f2.i[1] == 0);
}

struct InitPointer {
	int* p;
}

class InitObject {}

shared InitPointer gSharedPointer;
immutable InitPointer gImmutablePointer;
shared InitObject gSharedObject;

struct Members {
	shared InitPointer p;
	immutable(InitObject) o;
}

unittest default_initializer_qualifier {
	// A default initializer refers to nothing, so it has any qualifier.
	assert(gSharedPointer.p is null);
	assert(gImmutablePointer.p is null);
	assert(gSharedObject is null);

	shared InitPointer p;
	immutable InitPointer q;
	const InitObject o;
	assert(p.p is null && q.p is null && o is null);

	Members m;
	assert(m.p.p is null && m.o is null);
}
