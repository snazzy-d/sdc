//T error: cast_qualifier_nested_slice.d:4:2:
//T error: Can't cast int[][] to const(int)[][].
const(int)[][] f(int[][] x) {
	return x;
}
