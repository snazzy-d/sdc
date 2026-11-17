//T error: assign_cast_unconst.d:4:1:
//T error: Can't assign to the temporary value cast(int) x.
void f(ref const(int) x) {
	cast(int) x = 1;
}
