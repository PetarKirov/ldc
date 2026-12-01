module m;

int masked(int[] xs)
{
    alias g = (a, b) => a + b; alias h = (a) => a; alias k = x => x; return xs.length ? g(h(xs[0]), k(1)) : 0;
}

struct Point { int x; int y; }

T twice(T)(T v) { alias f = (a) => a * 2; return f(v); }
