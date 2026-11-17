//T error: cast_explicit_pointer_slice_const.d:4:11:
//T error: Can't take the address of the temporary value cast(const(int)*[]) x.
void f(int*[] x) {
	auto p = &cast(const(int)*[]) x;
}
