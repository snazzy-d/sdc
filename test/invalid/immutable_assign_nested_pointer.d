//T error: immutable_assign_nested_pointer.d:4:2:
//T error: Can't modify immutable(int*).
void f(immutable(int*)* p, immutable(int)* q) {
	*p = q;
}
