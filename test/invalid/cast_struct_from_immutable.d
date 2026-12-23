//T error: cast_struct_from_immutable.d:8:2:
//T error: Can't cast immutable(P) to P.
struct P {
	int* p;
}

P f(immutable(P) x) {
	return x;
}
