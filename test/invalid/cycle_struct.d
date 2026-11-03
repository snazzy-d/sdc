//T error: cycle_struct.d:4:3:
//T error: s depends on itself.
struct S {
	S s;
}
