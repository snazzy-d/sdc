//T error: cast_class_to_immutable.d:6:2:
//T error: Can't cast C to immutable(C).
class C {}

immutable(C) f(C x) {
	return x;
}
