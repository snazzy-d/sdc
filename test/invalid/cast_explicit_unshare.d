//T error: cast_explicit_unshare.d:4:11:
//T error: Can't take the address of the temporary value cast(int) x.
void f(shared(int) x) {
	auto p = &cast(int) x;
}
