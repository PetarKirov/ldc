// With --makedeps-bodies, the parser names the identifiers it generates by
// their location: a listed body that generates more of them than before
// (here, the template parameters of untyped lambda parameters) renames no
// symbol outside it, such as the mutex of a `synchronized` statement.

// RUN: rm -rf %t && mkdir -p %t
// RUN: cp %S/inputs/makedeps_bodies_ids/before.d %t/m.d
// RUN: %ldc -c -g -I%t %s -of=%t/before.o --makedeps-bodies=%t/before.bodies
// RUN: cp %S/inputs/makedeps_bodies_ids/after.d %t/m.d
// RUN: %ldc -c -g -I%t %s -of=%t/after.o --makedeps-bodies=%t/after.bodies
// RUN: FileCheck %s < %t/after.bodies
// RUN: cmp %t/before.o %t/after.o

// The body that changed is listed:
// CHECK: {{^}}module {{.*}}m.d{{$}}
// CHECK-NEXT: {{^}}32 145{{$}}

import m;

int main()
{
    int sum;
    foreach (i; 0 .. 3)
        sum += twice(i);
    synchronized
    {
        sum += masked([1, 2]);
    }
    auto o = new class Object { override string toString() => "x"; };
    return sum + Point(1, 2).x;
}
