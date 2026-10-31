//T error: cast_class_unconst.d:6:1:
//T error: Can't cast const(C) to C.
class C {}

C f(const(C) x) {
	return x;
}
