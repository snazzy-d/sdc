//T compiles:yes
//T has-passed:yes
//T retval:42
// Catch exceptions escaping a nested try statement.

class E1 : Exception {}
class E2 : Exception {}

int test(Exception x) {
	try {
		try {
			throw x;
		} catch (E1 e) {
			return 3;
		}
	} catch (E2 e) {
		return 5;
	}
}

int main() {
	try {
		return test(new E1()) + test(new E2());
	} catch (E2 e) {
		// FIXME: E2 escapes the try statement that catches it.
		return 42;
	}
}
