//T error: cast_upad_not_lvalue.d:7:2:
//T error: Can't take the address of the temporary value cast(int) ub.

int main() {
	ubyte ub = 1;
	int i;
	&cast(int) ub = i;
	return 0;
}
