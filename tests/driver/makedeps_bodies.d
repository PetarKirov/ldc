// --makedeps-bodies lists, per imported module it did not compile, the
// outermost function bodies the compilation parsed but never read, as the
// byte offsets of their first and last tokens.

// RUN: %ldc -c -unittest -of=%t.o -I%S/inputs/makedeps_bodies %s --makedeps-bodies=%t.bodies
// RUN: FileCheck %s < %t.bodies

// Called, shortened, member, outer, invariant and unused destructor bodies
// are only parsed, as is an uninstantiated template's; an imported module's
// unittest is only lexed. A body evaluated at compile time, instantiated,
// inferred or inlined is read, and so is a constructor's that its analysis
// wraps in a `try` first. A function literal's, which `__traits(isSame)`
// compares unanalysed, is never listed, nor a template nested in a body read.
// Nor is a string mixin's body, or one after a `#line`: they need not name a
// byte of the file.
// CHECK:      {{^}}module {{.*}}inputs{{/|\\}}makedeps_bodies{{/|\\}}bodies.d{{$}}
// CHECK-NEXT: {{^}}34 50{{$}}
// CHECK-NEXT: {{^}}73 81{{$}}
// CHECK-NEXT: {{^}}184 196{{$}}
// CHECK-NEXT: {{^}}315 327{{$}}
// CHECK-NEXT: {{^}}343 387{{$}}
// CHECK-NEXT: {{^}}417 435{{$}}
// CHECK-NEXT: {{^}}448 474{{$}}
// CHECK-NEXT: {{^}}503 505{{$}}
// CHECK-NOT:  {{^[0-9]}}

// The module compiled is not listed:
// CHECK-NOT:  makedeps_bodies.d

import bodies;

enum c = evaluated(3);
enum built = Built!int(5).v;
enum same = __traits(isSame, lambda, lambda);
enum nestedRead = withNested();

int main()
{
    return called(1) + shortened(2) + instantiated(3) + inferred(4) + inlined(5) + S().member() + outer() + c;
}
