//T error: assign_no_address_invalid_value.d:6:1:
//T error: Can't assign to the temporary value (a + 1).

void main() {
	int a;
	(a + 1) = "s";
}
