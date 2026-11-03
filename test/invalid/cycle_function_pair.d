//T error: cycle_function_pair.d:7:0:
//T error: g depends on itself.
auto f() {
	return g();
}

auto g() {
	return f();
}
