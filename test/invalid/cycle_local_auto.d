//T error: cycle_local_auto.d:4:6:
//T error: p depends on itself.
void f() {
	auto p = p;
}
