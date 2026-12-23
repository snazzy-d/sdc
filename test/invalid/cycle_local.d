//T error: cycle_local.d:4:6:
//T error: The variable p depends on itself.
void f() {
	int p = p;
}
