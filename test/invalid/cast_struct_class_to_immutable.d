//T error: cast_struct_class_to_immutable.d:10:1:
//T error: Can't cast R to immutable(R).
class C {}

struct R {
	C c;
}

immutable(R) f(R x) {
	return x;
}
