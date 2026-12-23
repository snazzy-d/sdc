//T error: assign_address_of_final.d:6:4:
//T error: Can't take the address of the final variable this.

class C {
	int bump() {
		&this = this;
	}
}
