//T error: assign_address_of_index.d:6:1:
//T error: Can't assign to the temporary value &a[0].

int main() {
	int[1] a;
	&a[0] = 1;
}
