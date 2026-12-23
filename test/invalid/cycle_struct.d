//T error: cycle_struct.d:4:4:
//T error: The field s depends on itself.
struct S {
	S s;
}
