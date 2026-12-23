//T error: cast_struct_class_unconst.d:10:2:
//T error: Can't cast const(R) to R.
class C {}

struct R {
	C c;
}

R f(const(R) x) {
	return x;
}
