//T error: cast_union_unconst.d:9:2:
//T error: Can't cast const(U) to U.
union U {
	int* p;
	int x;
}

U f(const(U) x) {
	return x;
}
