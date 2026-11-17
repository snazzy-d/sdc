//T error: cast_explicit_nested_pointer_from_immutable.d:4:11:
//T error: Can't take the address of the temporary value cast(const(int)**) x.
void f(immutable(int)** x) {
	auto p = &cast(const(int)**) x;
}
