//T compiles:yes
//T has-passed:yes
//T retval:6
// Run scope statements and finally blocks when leaving try statements.

class E1 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

void loop() {
	foreach (i; 0 .. 3) {
		try {
			scope(exit) log(1);
			scope(success) log(2);

			if (i == 0) {
				continue;
			}

			throw new E1();
		} catch (E1 e) {
			scope(exit) log(3);

			if (i == 1) {
				continue;
			}

			break;
		} finally {
			log(4);
		}
	}
}

uint ret() {
	try {
		scope(exit) log(5);
		try {
			scope(failure) log(6);
			throw new E1();
		} finally {
			log(7);
		}
	} catch (E1 e) {
		scope(success) log(8);
		return 9;
	} finally {
		log(9);
	}
}

void jump() {
	try {
		scope(exit) log(1);
		goto Exit;
	} finally {
		log(2);
	}

Exit:
	log(3);
}

int main() {
	try {
		return run();
	} catch (Exception e) {
		// FIXME: E1 escapes the try statement that catches it.
		return 6;
	}
}

uint run() {
	loop();
	if (trace != 214134134) {
		return 2;
	}

	trace = 0;
	if (ret() != 9) {
		return 3;
	}

	if (trace != 67589) {
		return 4;
	}

	trace = 0;
	jump();
	return trace == 123 ? 0 : 5;
}
