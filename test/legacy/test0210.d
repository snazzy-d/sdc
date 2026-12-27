//T compiles:yes
//T has-passed:yes
//T retval:3
// Unwind exceptions thrown in catch blocks.

class E1 : Exception {}
class E2 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

void test() {
	try {
		try {
			scope(failure) log(1);
			throw new E1();
		} catch (E1 e) {
			scope(exit) log(2);
			scope(failure) log(3);

			log(4);
			throw new E2();
		} finally {
			log(5);
		}
	} catch (E1 e) {
		log(6);
	}

	log(7);
}

int main() {
	try {
		test();
	} catch (E2 e) {
		return trace == 14325 ? 0 : 2;
	} catch (Exception e) {
		// FIXME: E1 escapes the try statements that catch it.
		return 3;
	}

	return 4;
}
