//T error: cast_struct_array_to_immutable.d:8:1:
//T error: Can't cast B to immutable(B).
struct B {
	int*[2] a;
}

immutable(B) f(B x) {
	return x;
}
