//T error: cycle_struct_size.d:3:0:
//T error: The layout of S depends on itself, through the field a and the return type of f.
struct S {
	int[f()] a;
}

auto f() {
	return S.sizeof;
}
