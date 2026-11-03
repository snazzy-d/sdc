//T error: cycle_auto_pair.d:4:5:
//T error: b depends on itself.
auto a = b;
auto b = a;
