//T error: ternary_struct_unconst.d:8:1:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

P f(bool c, const(P) x, P y) {
	return c ? x : y;
}
