//T error: assign_address_of_global.d:7:1:
//T error: Can't assign to the constant &g.

int g;

int main() {
	&g = 1;
}
