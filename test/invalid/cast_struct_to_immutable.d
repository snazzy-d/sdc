//T error: cast_struct_to_immutable.d:8:1:
//T error: Can't cast P to immutable(P).
struct P {
	int* p;
}

immutable(P) f(P x) {
	return x;
}
