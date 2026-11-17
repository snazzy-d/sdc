//T error: cast_address_immutable_shared.d:4:11:
//T error: Can't take the address of the temporary value cast(const(shared(int))) x.
void f(ref immutable(int) x) {
	auto p = &cast(const(shared(int))) x;
}
