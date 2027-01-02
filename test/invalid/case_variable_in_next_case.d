//T error: case_variable_in_next_case.d:9:11:
//T error: Symbol y has not been found.
uint f(uint x) {
	switch (x) {
		case 1:
			uint y = 3;
			goto case;
		case 2:
			return y;
		default:
			return 0;
	}
}

int main() {
	return f(1);
}
