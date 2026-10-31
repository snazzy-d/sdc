//T error: promote_class_const.d:7:3:
//T error: Can't cast const(A) to A.
class A {}
class B : A {}

A f(bool c, const(A) a, B b) {
	A r = c ? a : b;
	return r;
}
