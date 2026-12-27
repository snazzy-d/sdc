//T compiles:yes
//T has-passed:yes
//T retval:6
// Leave scope(failure) statements with their scope.

class E1 : Exception {}

uint trace;

void log(uint n) {
	trace = trace * 10 + n;
}

void block() {
	{
		scope(failure) log(1);
		log(2);
	}

	throw new E1();
}

void loop() {
	while (true) {
		scope(failure) log(3);
		break;
	}

	throw new E1();
}

void labeled() {
Outer:
	while (true) {
		while (true) {
			scope(failure) log(4);
			break Outer;
		}
	}

	throw new E1();
}

void select(uint n) {
	switch (n) {
		case 0:
			scope(failure) log(5);
			break;

		default:
			break;
	}

	throw new E1();
}

int main() {
	try {
		block();
		return 2;
	} catch (E1 e) {}

	try {
		loop();
		return 3;
	} catch (E1 e) {}

	try {
		labeled();
		return 4;
	} catch (E1 e) {}

	try {
		select(0);
		return 5;
	} catch (E1 e) {}

	// FIXME: Exceptions thrown after leaving the scope of a scope(failure)
	// statement run it.
	return trace == 2 ? 0 : 6;
}
