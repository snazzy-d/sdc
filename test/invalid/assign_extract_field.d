//T error: assign_extract_field.d:15:1:
//T error: Can't assign to the temporary value pair().x.

struct S {
	int x;
	int y;
}

S pair() {
	S s;
	return s;
}

int main() {
	pair().x = 1;
}
