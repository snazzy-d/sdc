//T error: cast_struct_const_to_immutable.d:8:2:
//T error: Can't cast const(P) to immutable(P).
struct P {
	int* p;
}

immutable(P) f(const(P) x) {
	return x;
}
