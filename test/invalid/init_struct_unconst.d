//T error: init_struct_unconst.d:8:4:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

void f(const(P) x) {
	P y = x;
}
