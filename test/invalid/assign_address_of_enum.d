//T error: assign_address_of_enum.d:7:3:
//T error: Can't take the address of the constant answer.

enum int answer = 42;

int main() {
	&answer = 1;
}
