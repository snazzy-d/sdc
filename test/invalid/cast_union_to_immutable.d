//T error: cast_union_to_immutable.d:9:2:
//T error: Can't cast U to immutable(U).
union U {
	int* p;
	int x;
}

immutable(U) f(U x) {
	return x;
}
