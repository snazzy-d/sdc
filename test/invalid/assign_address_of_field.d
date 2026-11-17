//T error: assign_address_of_field.d:10:1:
//T error: Can't assign to the temporary value &s.x.

struct S {
	int x;
}

int main() {
	S s;
	&s.x = 1;
}
