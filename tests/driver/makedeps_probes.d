// --makedeps-probes writes the searches of --makedeps-absent compactly: the
// import search roots, and per module looked up the root and candidate it
// resolved to; the -J roots, and per string import the root it resolved to;
// and verbatim the other absent paths. Expanded, it gives the paths of
// --makedeps-absent.

// RUN: %ldc -o- -I%S/inputs/makedeps_probes/a -I%S/inputs/makedeps_probes/b \
// RUN:   -J%S/inputs/makedeps_probes/j1 -J%S/inputs/makedeps_probes/j2 %s \
// RUN:   --makedeps-absent=%t.absent --makedeps-probes=%t.probes
// RUN: FileCheck %s < %t.probes

// The candidates in search order, then the import roots, the two of the
// command line among them and the working directory last:
// CHECK:      {{^}}format 1{{$}}
// CHECK-NEXT: {{^}}candidates .di .d {{/|\\}}package.di {{/|\\}}package.d .i .h .c{{$}}
// CHECK:      {{^}}root {{.*}}makedeps_probes{{/|\\}}a{{$}}
// CHECK-NEXT: {{^}}root {{.*}}makedeps_probes{{/|\\}}b{{$}}
// CHECK:      {{^}}root .{{$}}
// CHECK-NOT:  {{^}}root

// The modules, once each, in first-lookup order: `m` as b/m.d (root 1,
// candidate .d), the package `pkg` as a/pkg/package.d (root 0, candidate
// /package.d), `sub.n` as b/sub/n.d, though a/sub is missing, and the missing
// `opt`, looked for twice:
// CHECK:      {{^}}probe 1 1 m{{$}}
// CHECK:      {{^}}probe 0 3 pkg{{$}}
// CHECK:      {{^}}probe 1 1 sub{{/|\\}}n{{$}}
// CHECK:      {{^}}probe - - opt{{$}}
// CHECK-NOT:  {{^}}probe - - opt{{$}}

// The -J roots, then `data.txt` found in j2 and the missing `nope.txt`:
// CHECK:      {{^}}string-root {{.*}}makedeps_probes{{/|\\}}j1{{$}}
// CHECK-NEXT: {{^}}string-root {{.*}}makedeps_probes{{/|\\}}j2{{$}}
// CHECK-NEXT: {{^}}string 1 data.txt{{$}}
// CHECK-NEXT: {{^}}string - nope.txt{{$}}

// The automatic config file lookup's misses, verbatim:
// CHECK-NEXT: {{^}}absent {{.*}}ldc2.conf{{$}}

// Expanded, the probes give the paths --makedeps-absent lists:
// RUN: %ldc -run %S/inputs/makedeps_probes/expand.d %t.probes %t.absent \
// RUN:   | FileCheck %s --check-prefix=EQUAL
// EQUAL: {{^}}equal {{[0-9]+$}}

// A module found in the working directory, after every import root:
// RUN: cd %S/inputs/makedeps_probes/cwd && %ldc -o- -I../a main.d \
// RUN:   --makedeps-absent=%t.cwd.absent --makedeps-probes=%t.cwd.probes
// RUN: FileCheck %s --check-prefix=CWD < %t.cwd.probes
// CWD:      {{^}}root ../a{{$}}
// CWD:      {{^}}root .{{$}}
// CWD-NOT:  {{^}}root
// CWD:      {{^}}probe [[CWDROOT:[0-9]+]] 1 local{{$}}
// RUN: %ldc -run %S/inputs/makedeps_probes/expand.d %t.cwd.probes %t.cwd.absent \
// RUN:   | FileCheck %s --check-prefix=EQUAL

// --makedeps-probes alone writes the same:
// RUN: %ldc -o- -I%S/inputs/makedeps_probes/a -I%S/inputs/makedeps_probes/b \
// RUN:   -J%S/inputs/makedeps_probes/j1 -J%S/inputs/makedeps_probes/j2 %s \
// RUN:   --makedeps-probes=%t.alone
// RUN: diff %t.probes %t.alone

// A path with a newline cannot be written:
// RUN: not %ldc -o- -J%S/inputs/makedeps_probes/j2 -d-version=Newline %s \
// RUN:   -I%S/inputs/makedeps_probes/a -I%S/inputs/makedeps_probes/b \
// RUN:   --makedeps-probes=%t.newline 2>&1 | FileCheck %s --check-prefix=NEWLINE
// NEWLINE: cannot write `-makedeps-probes` file `{{.*}}`: path `bad{{$}}

import m;
import pkg;
import sub.n;

static if (__traits(compiles, { import opt; }))
    enum hasOpt = true;
else
    enum hasOpt = false;

static if (__traits(compiles, { import opt; }))
    enum hasOptAgain = true;

enum data = import("data.txt");
enum again = import("data.txt");

static if (is(typeof(import("nope.txt"))))
    enum hasNope = true;
else
    enum hasNope = false;

version (Newline)
    static assert(!is(typeof(import("bad\nname"))));

static assert(!hasOpt && !hasNope && m.x == 1 && pkg.y == 2 && sub.n.z == 3 && data == "data\n");
