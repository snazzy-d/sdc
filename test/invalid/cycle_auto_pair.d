//T error: cycle_auto_pair.d:3:5:
//T error: The variable a depends on itself, through the variable b.
auto a = b;
auto b = a;
