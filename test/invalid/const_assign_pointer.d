//T error: const_assign_pointer.d:4:2:
//T error: Can't modify const(int).
void f(const(int)* p) {
	*p = 1;
}
