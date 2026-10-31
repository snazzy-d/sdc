//T error: cast_struct_share.d:8:1:
//T error: Can't cast P to shared(P).
struct P {
	int* p;
}

shared(P) f(P x) {
	return x;
}
