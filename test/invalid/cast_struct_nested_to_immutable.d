//T error: cast_struct_nested_to_immutable.d:12:1:
//T error: Can't cast Q to immutable(Q).
struct P {
	int* p;
}

struct Q {
	P p;
}

immutable(Q) f(Q x) {
	return x;
}
