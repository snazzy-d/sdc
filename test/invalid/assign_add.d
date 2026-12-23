//T error: assign_add.d:6:2:
//T error: Can't assign to the temporary value (a + b).

int main() {
	int a, b;
	(a + b) = 1;
}
