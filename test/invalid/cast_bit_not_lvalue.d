//T error: cast_bit_not_lvalue.d:7:2:
//T error: Can't take the address of the temporary value cast(uint) i.

int main() {
	int i = 1;
	uint u;
	&cast(uint) i = u;
	return 0;
}
