//T error: cycle_function_pair.d:3:0:
//T error: The return type of f depends on itself, through the return type of g.
auto f() {
	return g();
}

auto g() {
	return f();
}
