//T compiles:yes
//T retval:3
// FIXME: Case 1 falls through into case 2.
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
