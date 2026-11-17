//T error: cast_explicit_immutable_share.d:4:11:
//T error: Can't take the address of the temporary value cast(shared(int)) x.
void f(immutable(int) x) {
	auto p = &cast(shared(int)) x;
}
