//T compiles:yes
//T retval:3
// FIXME: The variables of a case body are visible in the next ones.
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
