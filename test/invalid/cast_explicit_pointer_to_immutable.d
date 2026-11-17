//T error: cast_explicit_pointer_to_immutable.d:4:11:
//T error: Can't take the address of the temporary value cast(immutable(int)*) x.
void f(int* x) {
	auto p = &cast(immutable(int)*) x;
}
