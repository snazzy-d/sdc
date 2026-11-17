//T error: assign_cast_share.d:4:1:
//T error: Can't assign to the temporary value cast(shared(int)) x.
void f(ref int x) {
	cast(shared(int)) x = 1;
}
