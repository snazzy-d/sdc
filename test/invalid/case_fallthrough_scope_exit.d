//T error: case_fallthrough_scope_exit.d:9:3:
//T error: Fallthrough is disabled, use goto case.
uint n;

void f(uint x) {
	switch (x) {
		case 1:
			scope(exit) n++;
		case 2:
			n += 2;
			break;
		default:
			break;
	}
}

int main() {
	f(1);
	return n;
}
