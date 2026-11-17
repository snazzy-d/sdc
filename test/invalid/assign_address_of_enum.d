//T error: assign_address_of_enum.d:7:2:
//T error: Can't take the address of the constant answer.

enum int answer = 42;

int main() {
	&answer = 1;
}
