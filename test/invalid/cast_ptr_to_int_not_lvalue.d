//T error: cast_ptr_to_int_not_lvalue.d:7:2:
//T error: Can't take the address of the temporary value cast(ulong) p.

int main() {
	int i;
	int* p = &i;
	&cast(ulong) p = 0;
	return 0;
}
