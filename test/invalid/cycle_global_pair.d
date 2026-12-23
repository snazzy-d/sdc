//T error: cycle_global_pair.d:3:5:
//T error: The variable a depends on itself, through the variable b.
int a = b;
int b = a;
