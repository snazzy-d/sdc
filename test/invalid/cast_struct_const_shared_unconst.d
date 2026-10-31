//T error: cast_struct_const_shared_unconst.d:8:1:
//T error: Can't cast shared(const(P)) to shared(P).
struct P {
	int* p;
}

shared(P) f(const(shared(P)) x) {
	return x;
}
