//T error: assign_cast_unshare.d:4:1:
//T error: Can't assign to the temporary value cast(int) x.
void f(ref shared(int) x) {
	cast(int) x = 1;
}
