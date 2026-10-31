//T error: cast_struct_slice_to_immutable.d:8:1:
//T error: Can't cast L to immutable(L).
struct L {
	int[] s;
}

immutable(L) f(L x) {
	return x;
}
