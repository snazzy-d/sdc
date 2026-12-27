//T compiles:yes
//T has-passed:yes
//T retval:2
// Catch exceptions thrown in cleanup code while unwinding.

class E1 : Exception {}
class E2 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

void swallow() {
	try {
		throw new E2();
	} catch (E2 e) {
		log(1);
	}
}

void inCallee() {
	scope(exit) swallow();
	throw new E1();
}

void inScope() {
	scope(failure) {
		try {
			throw new E2();
		} catch (E2 e) {
			log(2);
		}
	}

	throw new E1();
}

uint inTry() {
	try {
		scope(failure) {
			try {
				throw new E2();
			} catch (E2 e) {
				log(3);
			}
		}

		throw new E1();
	} catch (E2 e) {
		return 4;
	} catch (E1 e) {
		return 0;
	}
}

int main() {
	try {
		return run();
	} catch (Exception e) {
		return 6;
	}
}

uint run() {
	try {
		inCallee();
	} catch (E2 e) {
		// FIXME: E2, caught in swallow, replaces E1.
		return 2;
	} catch (E1 e) {}

	try {
		inScope();
	} catch (E2 e) {
		return 3;
	} catch (E1 e) {}

	auto r = inTry();
	if (r != 0) {
		return r;
	}

	return trace == 123 ? 0 : 5;
}
