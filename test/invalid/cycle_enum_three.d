//T error: cycle_enum_three.d:4:5:
//T error: b depends on itself.
enum a = b;
enum b = c;
enum c = a;
