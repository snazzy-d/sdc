//T error: assign_overload_set.d:8:1:
//T error: Can't assign to the overload set f.

void f() {}
void f(int) {}

void main() {
	f = null;
}
