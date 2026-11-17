//T error: cast_int_to_ptr_not_lvalue.d:6:2:
//T error: Can't take the address of the temporary value cast(void*) i.

int main() {
	int i = 1;
	&cast(void*) i = null;
	return 0;
}
