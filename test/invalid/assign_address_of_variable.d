//T error: assign_address_of_variable.d:6:1:
//T error: Can't assign to the temporary value &a.

int main() {
	int a;
	&a = 1;
}
