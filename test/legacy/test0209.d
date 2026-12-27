//T compiles:yes
//T has-passed:yes
//T retval:2
// Run scope statements around nested try statements.

class E1 : Exception {}
class E2 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

void test(Exception x) {
	try {
		scope(exit) log(1);

		try {
			scope(failure) log(2);
			scope(exit) log(3);

			throw x;
		} catch (E1 e) {
			log(4);
		}

		scope(failure) log(5);
		log(6);
	} catch (E2 e) {
		log(7);
	}

	log(8);
}

int main() {
	try {
		test(new E1());
	} catch (Exception e) {
		// FIXME: E1 escapes the try statement that catches it.
		return 2;
	}

	if (trace != 324618) {
		return 3;
	}

	trace = 0;
	try {
		test(new E2());
	} catch (Exception e) {
		return 4;
	}

	return trace == 32178 ? 0 : 5;
}
