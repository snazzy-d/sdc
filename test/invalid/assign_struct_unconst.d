//T error: assign_struct_unconst.d:9:2:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

void f(const(P) x) {
	P y;
	y = x;
}
