//T error: assign_function.d:7:2:
//T error: Can't assign to the function f.

void f() {}

void main() {
	f = null;
}
