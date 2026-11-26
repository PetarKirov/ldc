// A `return` from a foreach body (lowered to an opApply delegate) makes every
// return of an sret function go through the special __result variable. If the
// function needs a GC closure, __result lives in that closure instead of
// aliasing the hidden return value, and must be copied to it on return.

// RUN: %ldc -run %s
// RUN: %ldc -O -run %s

struct S
{
    size_t[8] a;
}

int delegate() escape;

S fromAA(int[int] aa)
{
    int x = 7;
    int g() { return x; }
    escape = &g; // the frame becomes a GC closure

    foreach (k, v; aa)
        if (v == 1)
            return S([k, 0, 0, 0, 0, 0, 0, 0]);
    return S([1, 2, 3, 4, 5, 6, 7, 8]);
}

struct Range
{
    int opApply(scope int delegate(int) dg)
    {
        foreach (i; 0 .. 3)
            if (auto r = dg(i))
                return r;
        return 0;
    }
}

S fromOpApply(int stop)
{
    int x = 7;
    int g() { return x; }
    escape = &g;

    foreach (i; Range())
        if (i == stop)
            return S([i, 9, 9, 9, 9, 9, 9, 9]);
    return S([1, 2, 3, 4, 5, 6, 7, 8]);
}

void main()
{
    // the foreach body returns nothing: the function's own return
    assert(fromAA(null).a == [1, 2, 3, 4, 5, 6, 7, 8]);
    assert(fromOpApply(-1).a == [1, 2, 3, 4, 5, 6, 7, 8]);

    // the foreach body returns
    assert(fromAA([5: 1]).a == [5, 0, 0, 0, 0, 0, 0, 0]);
    assert(fromOpApply(2).a == [2, 9, 9, 9, 9, 9, 9, 9]);

    assert(escape() == 7);
}
