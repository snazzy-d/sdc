//T error: cast_explicit_slice_unconst.d:4:12:
//T error: Can't take the address of the temporary value cast(int[]) x.
void f(const(int)[] x) {
	auto p = &cast(int[]) x;
}
