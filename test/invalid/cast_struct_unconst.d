//T error: cast_struct_unconst.d:8:1:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

P f(const(P) x) {
	return x;
}
