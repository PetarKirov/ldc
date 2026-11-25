// A `scope` lazy variadic array keeps its arguments' frame on the stack: the
// caller allocates no closure, and the array of delegates is a stack slot.
// Without `scope`, the caller still allocates the closure.
// https://github.com/dlang/dmd/issues/22885

// RUN: %ldc -O0 -c -output-ll -of=%t.ll %s && FileCheck %s < %t.ll
// RUN: %ldc -O0 -preview=dip1000 -c -output-ll -of=%t.dip1000.ll %s && FileCheck %s < %t.dip1000.ll

alias Lz = int delegate() @safe pure nothrow @nogc;

int sum(scope Lz[] xs...) @safe pure nothrow @nogc
{
    int s;
    foreach (x; xs)
        s += x();
    return s;
}

int keep(Lz[] xs...) @safe pure nothrow @nogc => cast(int) xs.length;

// CHECK-LABEL: define{{.*}}6locals
int locals(int a, int b) @safe pure nothrow @nogc
{
    // CHECK-NOT: _d_allocmemory
    // CHECK: alloca [2 x { ptr, ptr }]
    // CHECK-NOT: _d_allocmemory
    // CHECK: ret i32
    return sum(a, b + 1);
}

// CHECK-LABEL: define{{.*}}6nested
int nested(int a) @safe pure nothrow @nogc
{
    // CHECK-NOT: _d_allocmemory
    // CHECK: ret i32
    return sum(sum(a), a);
}

// CHECK-LABEL: define{{.*}}9escapable
int escapable(int a) @safe pure nothrow
{
    // CHECK: call{{.*}}_d_allocmemory
    // CHECK: ret i32
    return keep(a);
}
