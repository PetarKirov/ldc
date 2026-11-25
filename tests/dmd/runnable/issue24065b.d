// REQUIRED_ARGS: -preview=dip1000
// https://github.com/dlang/dmd/issues/24065
// A closure that captures a plain local before a parameter still makes the
// parameter escape: `timed` and `after` must not be inferred `scope`, or the
// caller keeps the frame `register`'s delegates close over on its stack.

struct Case { void delegate() run, check; }
Case[] cases;
int seen;

void invokeAfter(A, R)(scope A after, ref R r) { after(r); }

Case makeCase(T, A)(T timed, A after)
{
    Case c;
    typeof(timed()) last;
    c.run = () { last = timed(); };
    c.check = () { invokeAfter(after, last); };
    return c;
}

void register(int k) { cases ~= makeCase(() => k, (ref int v) { seen = v; }); }

int clobber(int n)
{
    int[512] junk;
    foreach (i, ref j; junk)
        j = cast(int) i * n;
    return junk[n];
}

void main()
{
    register(42);
    cast(void) clobber(3);
    cases[0].run();
    cases[0].check();
    assert(seen == 42);
}
