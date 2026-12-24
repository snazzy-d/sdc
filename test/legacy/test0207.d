//T compiles:yes
//T has-passed:yes
//T retval:11
// Evaluate a function changing a global at compile time.
// Globals are not supposed to be usable during CTFE, but they are for now, so
// this tests the current behavior.

int counter;

int bump() {
	return ++counter;
}

int main() {
	enum A = bump();
	enum B = bump();
	return A * 10 + B;
}
