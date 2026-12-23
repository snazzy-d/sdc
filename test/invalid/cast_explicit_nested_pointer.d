//T error: cast_explicit_nested_pointer.d:4:12:
//T error: Can't take the address of the temporary value cast(int**) x.
void f(const(int)** x) {
	auto p = &cast(int**) x;
}
