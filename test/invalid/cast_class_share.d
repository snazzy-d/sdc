//T error: cast_class_share.d:6:1:
//T error: Can't cast C to shared(C).
class C {}

shared(C) f(C x) {
	return x;
}
