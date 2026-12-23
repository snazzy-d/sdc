//T error: cast_referred_class_slice.d:7:2:
//T error: Can't cast B[] to A[].
class A {}
class B : A {}

A[] f(B[] s) {
	return s;
}
