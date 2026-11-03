//T error: cycle_enum_pair.d:4:5:
//T error: b depends on itself.
enum a = b;
enum b = a;
