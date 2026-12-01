module bodies;

int called(int x) { return x + 1; }
int shortened(int x) => x - 1;
int evaluated(int x) { return x * 2; }
T instantiated(T)(T x) { return x; }
T uninstantiated(T)(T x) { return x; }
auto inferred(int x) { return x; }
pragma(inline, true) int inlined(int x) { return x + 3; }
struct S { int member() { return 1; } }
int outer() { int inner() { return 4; } return inner(); }
struct I { int x; invariant { assert(x >= 0); } }
unittest { assert(called(1) == 2); }
struct Destroyed { ~this() { } }
struct Built(T) { Destroyed d; int v; this(int x) { v = x * 2; } }
alias lambda = (a) { return a + 1; };
auto withNested() { static T nested(T)(T x) { return x; } return 1; }
mixin("int mixedIn() { return 5; }");
#line 100 "renamed.d"
int renamed() { return 6; }
