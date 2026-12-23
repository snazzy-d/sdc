//T error: const_assign_in_ctor.d:5:3:
//T error: Can't modify const(int).
struct S {
	this(const(int)* p) {
		*p = 1;
	}
}
