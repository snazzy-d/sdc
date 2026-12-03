//T error: cycle_function.d:3:0:
//T error: The return type of f depends on itself.
auto f() {
	return f();
}
