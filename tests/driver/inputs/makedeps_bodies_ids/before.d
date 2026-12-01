module m;

int masked(int[] xs)
{
    return xs.length ? xs[0] : 0;
}

struct Point { int x; int y; }

T twice(T)(T v) { alias f = (a) => a * 2; return f(v); }
