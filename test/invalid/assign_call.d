//T error: assign_call.d:9:1:
//T error: Can't assign to the temporary value foo().

int foo() {
	return 0;
}

int main() {
	foo() = 1;
}
