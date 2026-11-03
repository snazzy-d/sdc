//T error: cycle_function.d:3:0:
//T error: f depends on itself.
auto f() {
	return f();
}
