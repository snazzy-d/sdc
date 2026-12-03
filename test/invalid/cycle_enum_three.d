//T error: cycle_enum_three.d:3:5:
//T error: The constant a depends on itself, through the constant b and the constant c.
enum a = b;
enum b = c;
enum c = a;
