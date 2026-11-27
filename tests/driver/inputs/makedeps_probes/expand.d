// Expands a --makedeps-probes file into the absent candidates it stands for
// and compares them, as a set, with a --makedeps-absent file.
//   expand <probes> <absent>
// prints `equal <count>`, or each path in only one of them and exits with 1.

import std.algorithm : canFind, endsWith, findSplit, sort, startsWith;
import std.array : array;
import std.conv : to;
import std.file : readText;
import std.stdio : writeln;
import std.string : lineSplitter;

// As the compiler's FileName.combine joins them: a separator after a root
// that does not end in one (on Windows a backslash, and none after a drive's `:`).
string combine(string dir, string name)
{
    if (!dir.length)
        return name;
    const last = dir[$ - 1];
    version (Windows)
        return last == '/' || last == '\\' || last == ':' ? dir ~ name : dir ~ "\\" ~ name;
    else
        return last == '/' ? dir ~ name : dir ~ "/" ~ name;
}

bool[string] expandProbes(string text)
{
    string[] candidates, roots, stringRoots;
    struct Probe { string root, candidate, name; }
    Probe[] modules, strings;
    bool[string] paths;

    foreach (line; text.lineSplitter)
    {
        auto kv = line.findSplit(" ");
        const key = kv[0], rest = kv[2];
        switch (key)
        {
        case "format":
            assert(rest == "1", "unknown format " ~ rest);
            break;
        case "candidates":
            candidates = splitSpaces(rest);
            break;
        case "root": roots ~= rest; break;
        case "string-root": stringRoots ~= rest; break;
        case "probe":
            auto r = rest.findSplit(" ");
            auto c = r[2].findSplit(" ");
            modules ~= Probe(r[0], c[0], c[2]);
            break;
        case "string":
            auto r = rest.findSplit(" ");
            strings ~= Probe(r[0], null, r[2]);
            break;
        case "absent": paths[rest] = true; break;
        default: assert(0, "unknown entry: " ~ line);
        }
    }

    // The last root is the working directory, whose candidates are relative.
    string under(size_t root, string rel) =>
        root + 1 == roots.length ? rel : combine(roots[root], rel);

    foreach (p; modules)
    {
        const r = p.root == "-" ? roots.length : p.root.to!size_t;
        const c = p.candidate == "-" ? 0 : p.candidate.to!size_t;
        foreach (i; 0 .. r)
            foreach (s; candidates)
                paths[under(i, p.name ~ s)] = true;
        foreach (s; candidates[0 .. (r < roots.length ? c : 0)])
            paths[under(r, p.name ~ s)] = true;
    }
    foreach (p; strings)
    {
        const k = p.root == "-" ? stringRoots.length : p.root.to!size_t;
        foreach (i; 0 .. k)
            paths[combine(stringRoots[i], p.name)] = true;
    }
    return paths;
}

string[] splitSpaces(string s)
{
    string[] parts;
    while (s.length)
    {
        auto sp = s.findSplit(" ");
        parts ~= sp[0];
        s = sp[2];
    }
    return parts;
}

// A make rule: `target: \`, then a `  path \` line per prerequisite.
bool[string] readAbsent(string text)
{
    bool[string] paths;
    bool first = true;
    foreach (line; text.lineSplitter)
    {
        if (first) { first = false; continue; }
        if (!line.length) continue;
        assert(line.startsWith("  "), "not a prerequisite: " ~ line);
        auto path = line[2 .. $];
        if (path.endsWith(" \\"))
            path = path[0 .. $ - 2];
        string unescaped;
        for (size_t i = 0; i < path.length; i++)
        {
            if (path[i] == '$' && i + 1 < path.length && path[i + 1] == '$')
                i++;
            else if (path[i] == '\\' && i + 1 < path.length && " \t#".canFind(path[i + 1]))
                i++;
            unescaped ~= path[i];
        }
        paths[unescaped] = true;
    }
    return paths;
}

int main(string[] args)
{
    auto expanded = expandProbes(readText(args[1]));
    auto absent = readAbsent(readText(args[2]));
    auto onlyProbes = expanded.byKey.array.sort.array;
    bool equal = true;
    foreach (p; onlyProbes)
        if (p !in absent) { writeln("only in probes: ", p); equal = false; }
    foreach (p; absent.byKey.array.sort)
        if (p !in expanded) { writeln("only in absent: ", p); equal = false; }
    if (!equal)
        return 1;
    writeln("equal ", absent.length);
    return 0;
}
