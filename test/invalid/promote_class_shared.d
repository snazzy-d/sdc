//T error: promote_class_shared.d:7:9:
//T error: Can't coerce shared(B) to const(A).
class A {}
class B : A {}

auto f(bool c, const(A) a, shared(B) b) {
	return c ? a : b;
}
