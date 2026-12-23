//T error: cycle_local_auto.d:4:7:
//T error: The variable p depends on itself.
void f() {
	auto p = p;
}
