//T error: cast_explicit_array_const_pointer.d:4:11:
//T error: Can't take the address of the temporary value cast(int*[2]) x.
void f(const(int*)[2] x) {
	auto p = &cast(int*[2]) x;
}
