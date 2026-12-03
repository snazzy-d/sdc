//T error: cycle_local_enum.d:4:6:
//T error: The constant p depends on itself.
void f() {
	enum p = p;
}
