//T error: mutable_global_to_ubyte.d:7:8:
//T error: Can't cast int to ubyte

int answer = 42;

int main() {
	ubyte b = answer;
}
