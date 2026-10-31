//T error: cast_struct_array_unconst.d:8:1:
//T error: Can't cast const(B) to B.
struct B {
	int*[2] a;
}

B f(const(B) x) {
	return x;
}
