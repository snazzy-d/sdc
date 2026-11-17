//T error: cast_explicit_pointer_from_immutable.d:4:11:
//T error: Can't take the address of the temporary value cast(int*) x.
void f(immutable(int)* x) {
	auto p = &cast(int*) x;
}
