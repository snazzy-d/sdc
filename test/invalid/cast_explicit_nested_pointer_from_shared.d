//T error: cast_explicit_nested_pointer_from_shared.d:4:11:
//T error: Can't take the address of the temporary value cast(const(shared(int))**) x.
void f(shared(int)** x) {
	auto p = &cast(const(shared(int))**) x;
}
