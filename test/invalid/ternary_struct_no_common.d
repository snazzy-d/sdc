//T error: ternary_struct_no_common.d:8:8:
//T error: Incompatible struct type shared(P) and const(P).
struct P {
	int* p;
}

auto f(bool c, const(P) a, shared(P) b) {
	return c ? a : b;
}
