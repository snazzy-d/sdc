//T error: argument_struct_unconst.d:10:4:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

void g(P y);

void f(const(P) x) {
	g(x);
}
