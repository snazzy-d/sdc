//T error: cast_class_unshare.d:6:2:
//T error: Can't cast shared(C) to C.
class C {}

C f(shared(C) x) {
	return x;
}
