//T error: cast_uint_to_ptr_not_lvalue.d:6:2:
//T error: Can't take the address of the temporary value cast(void*) u.

int main() {
	uint u = 1;
	&cast(void*) u = null;
	return 0;
}
