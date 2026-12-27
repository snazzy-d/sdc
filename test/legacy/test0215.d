//T compiles:yes
//T has-passed:yes
//T retval:2
// Destroy variables when unwinding through nested try statements.

class E1 : Exception {}
class E2 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

struct S {
	uint n;

	~this() {
		log(n);
	}
}

void test() {
	try {
		S s;
		s.n = 1;

		try {
			S t;
			t.n = 2;

			scope(exit) log(3);
			throw new E1();
		} catch (E2 e) {
			log(4);
		}
	} catch (E1 e) {
		log(5);
	}
}

int main() {
	try {
		test();
	} catch (Exception e) {
		// FIXME: E1 escapes the try statement that catches it.
		return 2;
	}

	return trace == 3215 ? 0 : 3;
}
