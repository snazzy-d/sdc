//T error: cycle_local.d:4:5:
//T error: The variable p depends on itself.
void f() {
	int p = p;
}
