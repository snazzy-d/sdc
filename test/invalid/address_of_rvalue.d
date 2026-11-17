//T error: address_of_rvalue.d:5:9:
//T error: Can't take the address of the constant 1.

int* foo() {
	return &1;
}
