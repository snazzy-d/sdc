//T error: foreach_struct_unconst.d:8:10:
//T error: Can't cast const(P) to P.
struct P {
	int* p;
}

void f(const(P)[] xs) {
	foreach (P y; xs) {}
}
