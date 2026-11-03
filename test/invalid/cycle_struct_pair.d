//T error: cycle_struct_pair.d:8:3:
//T error: a depends on itself.
struct A {
	B b;
}

struct B {
	A a;
}
