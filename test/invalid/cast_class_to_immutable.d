//T error: cast_class_to_immutable.d:6:1:
//T error: Can't cast C to immutable(C).
class C {}

immutable(C) f(C x) {
	return x;
}
