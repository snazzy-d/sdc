//T error: ref_return_qualifier.d:4:2:
//T error: Can't bind int* to ref const(int)*.
ref const(int)* f(ref int* x) {
	return x;
}
