//T compiles:yes
//T has-passed:no
//T retval:0
// Unwind exceptions thrown in finally blocks.

class E1 : Exception {}
class E2 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

// FIXME: The landing pad into the finally block neither catches nor cleans
// up, which LLVM rejects.
void onSuccess() {
	try {
		log(1);
	} finally {
		throw new E2();
	}
}

void onFailure() {
	scope(exit) log(2);

	try {
		throw new E1();
	} finally {
		throw new E2();
	}
}

int main() {
	try {
		onSuccess();
		return 2;
	} catch (E2 e) {
		log(3);
	} catch (Exception e) {
		return 3;
	}

	try {
		onFailure();
		return 4;
	} catch (Exception e) {}

	return trace == 132 ? 0 : 5;
}
