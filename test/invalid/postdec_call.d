//T error: postdec_call.d:9:9:
//T error: Expected an lvalue.

int g() {
	return 42;
}

int f() {
	return g()--;
}
