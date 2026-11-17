//T error: cast_trunc_not_lvalue.d:7:2:
//T error: Can't take the address of the temporary value cast(byte) i.

int main() {
	int i = 1;
	byte b;
	&cast(byte) i = b;
	return 0;
}
