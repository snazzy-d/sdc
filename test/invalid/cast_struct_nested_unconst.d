//T error: cast_struct_nested_unconst.d:12:2:
//T error: Can't cast const(Q) to Q.
struct P {
	int* p;
}

struct Q {
	P p;
}

Q f(const(Q) x) {
	return x;
}
