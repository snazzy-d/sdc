//T error: assign_address_of_call.d:10:1:
//T error: Can't assign to the temporary value &slot().

ref int slot() {
	static int x;
	return x;
}

int main() {
	&slot() = 1;
}
