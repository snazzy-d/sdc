//T error: mixin:1:1:
//T error: Expected '`' to end string literal, not the end of the input.
//T error: unfinished_mixin.d:6:12:
//T error: mixed in at

string s = mixin("`plop");
