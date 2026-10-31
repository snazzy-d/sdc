//T error: new_class_to_immutable.d:6:1:
//T error: Can't cast C to immutable(C).
class C {}

immutable(C) f() {
	return new C();
}
