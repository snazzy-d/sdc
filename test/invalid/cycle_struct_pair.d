//T error: cycle_struct_pair.d:4:3:
//T error: The field b depends on itself, through the field a.
struct A {
	B b;
}

struct B {
	A a;
}
