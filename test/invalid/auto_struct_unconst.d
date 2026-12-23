//T error: auto_struct_unconst.d:9:2:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

P f(const(P) x) {
	auto y = x;
	return y;
}
