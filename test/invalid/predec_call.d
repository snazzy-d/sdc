//T error: predec_call.d:9:11:
//T error: Expected an lvalue.

int g() {
	return 42;
}

int f() {
	return --g();
}
