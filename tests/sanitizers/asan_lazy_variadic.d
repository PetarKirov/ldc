// AddressSanitizer: a lazy variadic array's delegates read the caller's frame.
// With a declared `scope` they run during the call, on the caller's stack;
// without it they may escape, so they read a closure. Neither reads a dead
// frame, even with deep recursion through the calls.
// https://github.com/dlang/dmd/issues/22885

// REQUIRES: ASan, RTSupportsSanitizers

// RUN: %ldc -g -fsanitize=address -preview=dip1000 %s -of=%t%exe
// RUN: %env_asan_opts=detect_stack_use_after_return=true %t%exe 2>&1 | FileCheck %s

import core.stdc.stdio : printf;

alias Lz = int delegate() @safe pure nothrow @nogc;
alias LzT = int delegate() @safe;

int sum(scope Lz[] xs...) @safe pure nothrow @nogc
{
    int s;
    foreach (x; xs)
        s += x();
    return s;
}

int deep(int n) @safe pure nothrow @nogc => n == 0 ? 0 : sum(n, deep(n - 1));

int bigFrame(int n) @safe pure nothrow @nogc
{
    int[256] frame = n;
    return sum(frame[0], frame[$ - 1], n ? bigFrame(n - 1) : 0);
}

LzT[] stash;
void keep(LzT[] xs...) @safe { stash ~= xs; }
void keepCaller(int a) @safe { keep(a, a * 2); }
int clobber(int n) @safe { int[512] junk; foreach (i, ref j; junk) j = cast(int) i * n; return junk[n]; }

void main()
{
    assert(deep(2000) == 2000 * 2001 / 2);
    assert(bigFrame(100) == 100 * 101);
    keepCaller(5);
    cast(void) clobber(3);
    assert(stash[0]() == 5 && stash[1]() == 10);
    // CHECK: OK
    printf("OK\n");
}
