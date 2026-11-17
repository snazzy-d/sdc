//T error: cast_explicit_pointer_through_shared.d:4:11:
//T error: Can't take the address of the temporary value cast(int*) cast(shared(int*)) x.
void f(shared(int)* x) {
	auto p = &cast(int*) cast(shared(int*)) x;
}
