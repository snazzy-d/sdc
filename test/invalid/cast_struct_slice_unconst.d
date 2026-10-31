//T error: cast_struct_slice_unconst.d:8:1:
//T error: Can't cast const(L) to L.
struct L {
	int[] s;
}

L f(const(L) x) {
	return x;
}
