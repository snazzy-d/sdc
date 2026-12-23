//T error: array_size_expression.d:5:13:
//T error: Can't cast immutable(char[]) to ulong.

alias I = int;
alias A = I["a"];

A a;
