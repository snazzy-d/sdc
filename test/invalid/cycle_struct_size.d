//T error: cycle_struct_size.d:4:10:
//T error: a depends on itself.
struct S {
	int[f()] a;
}

auto f() {
	return S.sizeof;
}
