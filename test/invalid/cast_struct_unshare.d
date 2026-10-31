//T error: cast_struct_unshare.d:8:1:
//T error: Can't cast shared(P) to P.
struct P {
	int* p;
}

P f(shared(P) x) {
	return x;
}
