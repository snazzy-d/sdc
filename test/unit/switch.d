unittest labeled_break_switch {
	uint k;
	Sw: switch (k) {
		default:
			foreach (i; 0 .. 42) {
				k = i;
				if (i > 3) {
					break Sw;
				}
			}

			assert(0);
	}

	assert(k == 4);
}

class CaseException : Exception {}

uint caseTrace;

void caseLog(uint n) {
	caseTrace = caseTrace * 10 + n;
}

struct CaseDestroy {
	~this() {
		caseLog(5);
	}
}

uint runCase(void function(uint) f, uint x) {
	caseTrace = 0;
	try {
		f(x);
	} catch (CaseException e) {}

	return caseTrace;
}

void exitCase(uint x) {
	switch (x) {
		case 1:
			scope(exit) caseLog(1);
			caseLog(2);
			goto case;

		case 2:
			caseLog(3);
			break;

		default:
			break;
	}

	caseLog(4);
}

void destroyCase(uint x) {
	switch (x) {
		case 1:
			CaseDestroy d;
			caseLog(6);
			goto case;

		case 2:
			caseLog(7);
			break;

		default:
			break;
	}
}

void failureCase(uint x) {
	switch (x) {
		case 1:
			scope(failure) caseLog(8);
			caseLog(9);
			goto case;

		case 2:
			throw new CaseException();

		default:
			break;
	}
}

unittest case_scope_exit {
	assert(runCase(&exitCase, 1) == 2134);
	assert(runCase(&exitCase, 2) == 34);
}

unittest case_destroy {
	assert(runCase(&destroyCase, 1) == 657);
	assert(runCase(&destroyCase, 2) == 7);
}

unittest case_scope_failure {
	assert(runCase(&failureCase, 1) == 9);
	assert(runCase(&failureCase, 2) == 0);
}

void exitIf(uint x) {
	switch (x) {
		case 1:
			if (x == 1) {
				break;

			case 2:
				scope(exit) caseLog(1);
				caseLog(2);
				goto case;

			case 3:
				caseLog(3);
			}

			caseLog(4);
			break;

		default:
			break;
	}
}

void exitLoop(uint x) {
	uint n;
	switch (x) {
		case 1:
			while (n < 2) {
				caseLog(1);
				break;

			case 2:
				scope(exit) caseLog(2);
				caseLog(3);
				goto case;

			case 3:
				caseLog(4);
				n++;
			}

			break;

		default:
			break;
	}
}

unittest case_scope_exit_in_if {
	assert(runCase(&exitIf, 2) == 2134);
	assert(runCase(&exitIf, 3) == 34);
}

unittest case_scope_exit_in_loop {
	assert(runCase(&exitLoop, 2) == 3241);
	assert(runCase(&exitLoop, 3) == 41);
}
