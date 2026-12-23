//T error: deref_array.d:6:9:
//T error: Only pointers can be dereferenced.

int main() {
	int[2] a;
	return *a;
}
