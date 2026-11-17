//T error: cast_int_to_bool_not_lvalue.d:6:2:
//T error: Can't take the address of the temporary value cast(bool) i.

int main() {
	int i = 1;
	&cast(bool) i = true;
	return 0;
}
