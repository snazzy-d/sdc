//T error: cycle_enum_pair.d:3:5:
//T error: The constant a depends on itself, through the constant b.
enum a = b;
enum b = a;
