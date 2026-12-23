//T error: ref_argument_to_immutable.d:6:4:
//T error: Can't bind int to ref immutable(int).
void f(ref immutable(int) x);

void g(int y) {
	f(y);
}
