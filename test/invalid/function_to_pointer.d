//T error: function_to_pointer.d:6:7:
//T error: Can't cast void function() to int*.
void f();

auto g() {
	int* fp = &f;
	return fp;
}
