//T error: immutable_postinc.d:4:2:
//T error: Can't modify immutable(int).
void f(immutable(int)* p) {
	(*p)++;
}
