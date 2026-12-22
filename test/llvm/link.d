// NOTE: Do not autogenerate
// RUN: rm -rf %t && mkdir -p %t/tmp && cp %s %t/link.d
// RUN: echo "int main() { return undefined; }" > %t/fail.d
// RUN: cd %t && env TMPDIR=%t/tmp %sdc -I . link.d -o link
// RUN: cd %t && env TMPDIR=%t/tmp not %sdc -I . fail.d -o fail 2>&1 \
// RUN:   | FileCheck %s --check-prefix=FAIL
// RUN: %t/link
// RUN: cd %t && find . | sort | FileCheck %s --match-full-lines

// FAIL: {{.*}}Symbol undefined has not been found.

// CHECK:      .
// CHECK-NEXT: ./fail.d
// CHECK-NEXT: ./link
// CHECK-NEXT: ./link.d
// CHECK-NEXT: ./link.o
// CHECK-NEXT: ./tmp
// CHECK-NOT:  {{.+}}

int main() {
	return 0;
}
