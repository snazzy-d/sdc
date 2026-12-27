//T compiles:yes
//T has-passed:no
//T retval:0
// Catch exceptions unwinding through cleanup code that starts with a try or
// scope statement.

class E1 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

uint withTry(Exception x) {
	try {
		scope(failure) {
			try {
				log(1);
			} catch (E1 e) {
				log(2);
			}
		}

		throw x;
	} catch (Exception e) {
		return 3;
	}
}

uint withScope(Exception x) {
	try {
		scope(exit) {
			scope(exit) log(4);
			log(5);
		}

		throw x;
	} catch (Exception e) {
		return 6;
	}
}

int main() {
	try {
		// FIXME: The exception escapes the try statement that catches it
		// after the personality found it would be caught, which aborts.
		if (withTry(new E1()) != 3) {
			return 2;
		}

		if (withScope(new E1()) != 6) {
			return 3;
		}
	} catch (Exception e) {
		return 4;
	}

	return trace == 154 ? 0 : 5;
}
