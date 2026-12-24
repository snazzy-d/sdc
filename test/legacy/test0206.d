//T compiles:yes
//T has-passed:yes
//T retval:64
// Evaluate a deep call chain at compile time.

uint chain(uint N)() {
	static if (N == 0) {
		return 0;
	} else {
		return chain!(N - 1)() + 1;
	}
}

int main() {
	enum C = chain!64();
	return C;
}
