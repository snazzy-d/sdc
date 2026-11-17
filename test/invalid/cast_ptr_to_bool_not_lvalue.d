//T error: cast_ptr_to_bool_not_lvalue.d:7:2:
//T error: Can't take the address of the temporary value cast(bool) p.

int main() {
	int i;
	int* p = &i;
	&cast(bool) p = true;
	return 0;
}
