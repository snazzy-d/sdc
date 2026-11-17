//T error: ternary_non_lvalue.d:5:1:
//T error: Can't assign to the temporary value (true ? a : 5).
void test() {
	int a = 1;
	(true ? a : 5) = 1;
}
