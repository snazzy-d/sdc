//T error: cast_explicit_pointer_to_shared.d:4:11:
//T error: Can't take the address of the temporary value cast(shared(int)*) x.
void f(int* x) {
	auto p = &cast(shared(int)*) x;
}
