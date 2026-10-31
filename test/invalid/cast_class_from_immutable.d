//T error: cast_class_from_immutable.d:6:1:
//T error: Can't cast immutable(C) to C.
class C {}

C f(immutable(C) x) {
	return x;
}
