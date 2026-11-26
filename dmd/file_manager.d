/**
 * Read a file from disk and store it in memory.
 *
 * Copyright: Copyright (C) 1999-2026 by The D Language Foundation, All Rights Reserved
 * License:   $(LINK2 https://www.boost.org/LICENSE_1_0.txt, Boost License 1.0)
 * Source:    $(LINK2 https://github.com/dlang/dmd/blob/master/compiler/src/dmd/file_manager.d, _file_manager.d)
 * Documentation:  https://dlang.org/phobos/dmd_file_manager.html
 * Coverage:    https://codecov.io/gh/dlang/dmd/src/master/compiler/src/dmd/file_manager.d
 */

module dmd.file_manager;

import core.stdc.stdio;
import dmd.common.outbuffer;
import dmd.root.stringtable : StringTable;
import dmd.root.file : File;
import dmd.root.filename : FileName, isDirSeparator;
import dmd.root.string : toDString;
import dmd.globals;
import dmd.identifier;
import dmd.location;

enum package_d  = "package." ~ mars_ext;
enum package_di = "package." ~ hdr_ext;

/* The candidates FileManager.lookForSourceFile() probes for a module, in
 * order: the module file with each of `moduleExtensions`, the package file
 * of its directory, each of `packageFiles`, then the module file with each of
 * `importCExtensions`.
 */
private immutable string[2] moduleExtensions = [hdr_ext, mars_ext];
private immutable string[2] packageFiles = [package_di, package_d];
private immutable string[3] importCExtensions = [i_ext, h_ext, c_ext];

/**
 * Write the candidates FileManager.lookForSourceFile() probes for a module,
 * in order, each preceded by a space: the suffix that appended to the
 * module's file name (without extension) gives the candidate, as
 * ` .di .d /package.di /package.d .i .h .c`. For `-makedeps-probes`.
 * Params:
 *   buf = outbuffer to write into
 */
void writeModuleCandidates(ref OutBuffer buf) nothrow
{
    version (Windows)
        enum separator = '\\';
    else
        enum separator = '/';

    foreach (ext; moduleExtensions)
    {
        buf.writestring(" .");
        buf.writestring(ext);
    }
    foreach (file; packageFiles)
    {
        buf.writeByte(' ');
        buf.writeByte(separator);
        buf.writestring(file);
    }
    foreach (ext; importCExtensions)
    {
        buf.writestring(" .");
        buf.writestring(ext);
    }
}

/// Returns: whether a file with `name` is a special "package.d" module
bool isPackageFileName(scope FileName fileName) nothrow
{
    return FileName.equals(fileName.name, package_d) || FileName.equals(fileName.name, package_di);
}

// A path stack that allows one to go up and down the path using directory
// separators. `cur` is the current path, `up` goes up one path, `down` goes
// down one path. if `up` or `down` return false, there are no further paths.
private struct PathStack
{
    private const(char)[] path;
    private size_t pos;

    @safe @nogc nothrow pure:

    this(const(char)[] p)
    {
        path = p;
        pos = p.length;
    }

    const(char)[] cur()
    {
        return path[0 .. pos];
    }

    bool up()
    {
        if (pos == 0)
            return false;
        while (--pos != 0)
            if (isDirSeparator(path[pos]))
                return true;
        return false;
    }

    bool down()
    {
        if (pos == path.length)
            return false;
        while (++pos != path.length)
            if (isDirSeparator(path[pos]))
                return true;
        return false;
    }
}

/***************************
 * Cache path lookups so the operating system
 * is only consulted once for each path.
 */
private struct PathCache
{
    /* for filespec "a/b/c/d.ext"
     * a b and c are directories, a, a/b, a/b/c are paths.
     */

    StringTable!(bool) pathStatus;      // cached value of does a path exist or not

  nothrow:

    /**
     * Determine if the path part of path/filename exists.
     * Cache the results for the path and each left-justified subpath of the path.
     * Params:
     *  filespec = path/filename
     * Returns:
     *  true if path exists, false if it does not
     */
    bool pathExists(const(char)[] filespec) nothrow
    {
        /* look for the longest leftmost parent path that is cached
         * by starting at the right and working to the left
         */
        bool exists = true;
        auto st = PathStack(filespec);
        while (st.up)
        {
            if (auto cached = pathStatus.lookup(st.cur))
            {
                exists = cached.value;
                break;
            }
        }
        /* found a parent path that is cached (or reached the left end of the path).
         * Now move right caching the results of those directories.
         * Once a directory is found to not exist, all the directories
         * to the right of it do not exist
         */
        while (st.down)
        {
            if (!exists)
                pathStatus.insert(st.cur, false);
            else
                exists = pathStatus.insert(st.cur, FileName.exists(st.cur) == 2).value;
        }

        return exists;
    }

    /**
     * Ask if path ends in a directory.
     * Cache result for speed.
     * Params:
     *  path = a path
     * Returns:
     *  true if it's a path, false if not
     */
    bool isExistingPath(const char[] path)
    {
        auto cached = pathStatus.lookup(path);
        if (!cached)
            cached = pathStatus.insert(path, FileName.exists(path) == 2);
        return cached.value;
    }
}

final class FileManager
{
    private StringTable!(const(ubyte)[]) files;  // contents of files indexed by file name

    private PathCache pathCache;

    ///
    public this () nothrow
    {
        this.files._init();
        this.pathCache.pathStatus._init();
    }

nothrow:
    /********************************************
    * Look for the source file if it's different from filename.
    * Look for .di, .d, directory, and along global.path.
    * Does not open the file.
    * Params:
    *      filename = as supplied by the user
    *      pathsInfo = pathsInfo to look for filename with metadata
    *      whichPathFoundThis = Which path from `path` was used in determining the output path, or -1 if unknown.
    * Returns:
    *      the found file name or
    *      `null` if it is not different from filename.
    */
    const(char)[] lookForSourceFile(const char[] filename, const ImportPathInfo[] pathsInfo, out ptrdiff_t whichPathFoundThis)
    {
        //printf("lookForSourceFile(`%.*s`)\n", cast(int)filename.length, filename.ptr);
        /* Search along pathsInfo[] for .di file, then .d file.
        */

        whichPathFoundThis = -1;

        // List of extensions to match, in order of precedence.
        const(char)[][moduleExtensions.length] extensions;
        foreach (i, ext; moduleExtensions)
            extensions[i] = FileName.forceExt(filename, ext);
        const(char)[][importCExtensions.length] importCextensions;
        foreach (i, ext; importCExtensions)
            importCextensions[i] = FileName.forceExt(filename, ext);
        scope(exit)
        {
            foreach (ext; extensions)
                FileName.free(ext.ptr);
            foreach (ext; importCextensions)
                FileName.free(ext.ptr);
        }

        /* For `-makedeps-absent`, record the candidates within directory
         * `path` that precede candidate number `found`, in the order
         * lookForSourceFileInPath() probes them: mod.di, mod.d,
         * mod/package.di, mod/package.d, then the ImportC extensions.
         * Only files are recorded, never directories: a candidate whose
         * parent directory is missing (which pathExists() finds without
         * probing the file) stands for that directory too, as creating
         * the file creates it. So the package files count even when
         * mod/ is not a directory. `size_t.max` records every candidate.
         * A null `path` (the working directory) records the relative
         * candidates. For `-makedeps-probes`, those of a search along the
         * import paths follow from addModuleProbe(); only those of an
         * absolute `filename` are listed as they are.
         */
        const searched = !FileName.absolute(filename);
        void recordAbsentCandidates(const char[] path, size_t found)
        {
            import dmd.deps : addAbsentDep;

            if (!global.params.makeDepsAbsent.doOutput &&
                !(global.params.makeDepsProbes.doOutput && !searched))
                return;

            size_t index;
            void record(const char[] dir, const char[] name)
            {
                if (index++ >= found)
                    return;
                const candidate = FileName.combine(dir, name);
                addAbsentDep(candidate, !searched);
                if (candidate.ptr != name.ptr)
                    FileName.free(candidate.ptr);
            }

            foreach (ext; extensions)
                record(path, ext);
            const n = FileName.combine(path, FileName.sansExt(filename));
            foreach (file; packageFiles)
                record(n, file);
            if (n.ptr != filename.ptr)
                FileName.free(n.ptr);
            foreach (ext; importCextensions)
                record(path, ext);
        }

        /* Search for all combinations of files (mod.di, mod.d, mod/package.d, ...)
         * within in directory `path`. `found` is set to the index of the
         * candidate found, in the order of writeModuleCandidates().
         */
        const(char)[] lookForSourceFileInPath(const char[] path, out size_t found)
        {
            // When checking for modules locally, combine won't allocate a new string.
            bool checkLocal = path is null;
            void freePath(const(char)[] p)
            {
                if (checkLocal)
                    return;
                FileName.free(p.ptr);
            }

            const p = FileName.combine(path, filename);
            scope(exit) freePath(p);
            if (!pathCache.pathExists(p))
            {
                recordAbsentCandidates(path, size_t.max);
                return null; // no need to check for anything else.
            }

            // Search for any file matching {path}/{file}.{ext}
            foreach (i, ext; extensions)
            {
                const file = FileName.combine(path, ext);
                if (FileName.exists(file) == 1)
                {
                    import dmd.root.rmem : xarraydup;
                    recordAbsentCandidates(path, i);
                    found = i;
                    return checkLocal ? file.xarraydup : file;
                }
                freePath(file);
            }

            const n = FileName.combine(path, FileName.sansExt(filename));
            scope(exit) freePath(n);
            if (pathCache.isExistingPath(n))
            {
                /* The filename exists but it's a directory.
                 * Therefore, the result should be: filename/package.d
                 * iff filename/package.d is a file
                 */
                foreach (i, file; packageFiles)
                {
                    const nf = FileName.combine(n, file);
                    if (FileName.exists(nf) == 1)
                    {
                        recordAbsentCandidates(path, extensions.length + i);
                        found = extensions.length + i;
                        return nf;
                    }
                    FileName.free(nf.ptr);
                }
            }

            /* Search for any file with importC extensions after all attempts
               to find a D module/package in the path are exhausted.  */
            foreach (i, ext; importCextensions)
            {
                const file = FileName.combine(path, ext);
                if (FileName.exists(file) == 1)
                {
                    import dmd.root.rmem : xarraydup;
                    recordAbsentCandidates(path, extensions.length + packageFiles.length + i);
                    found = extensions.length + packageFiles.length + i;
                    return checkLocal ? file.xarraydup : file;
                }
                freePath(file);
            }
            recordAbsentCandidates(path, size_t.max);
            return null;
        }

        import dmd.deps : addModuleProbe;

        size_t found;
        // First see if module is found in any search paths.
        if (searched)
        {
            foreach (pathIndex, entry; pathsInfo)
            {
                if (auto s = lookForSourceFileInPath(entry.path.toDString(), found))
                {
                    whichPathFoundThis = pathIndex;
                    addModuleProbe(filename, pathIndex, found);
                    return s;
                }
            }
        }
        // No modules found, check for the module locally.
        if (auto s = lookForSourceFileInPath(null, found))
        {
            if (searched)
                addModuleProbe(filename, pathsInfo.length, found);
            return s;
        }

        if (searched)
            addModuleProbe(filename, -1, -1);
        return null;
    }

    /**
     * Retrieve the cached contents of the file given by `filename`.
     * If the file has not been read before, read it and add the contents
     * to the file cache.
     * Params:
     *  filename = the name of the file
     * Returns:
     *  the contents of the file, or `null` if it could not be read or was empty
     */
    const(ubyte)[] getFileContents(FileName filename)
    {
        const name = filename.toString;
        if (auto val = files.lookup(name))      // if `name` is cached
            return val.value;                   // return its contents

        if (FileName.exists(name) != 1) // if not an ordinary file
            return null;

        OutBuffer buf;
        if (File.read(name, buf))
            return null;        // failed

        buf.write32(0);         // terminating dchar 0

        const length = buf.length;
        const ubyte[] fb = cast(ubyte[])(buf.extractSlice()[0 .. length - 4]);
        if (files.insert(name, fb) is null)
            assert(0, "Insert after lookup failure should never return `null`");

        version (IN_LLVM)
        {
            import dmd.deps : recordFileDigest;
            recordFileDigest(name, fb);
        }

        return fb;
    }

    /**
     * Adds the contents of a file to the table.
     * Params:
     *  filename = name of the file
     *  buffer = contents of the file
     * Returns:
     *  the buffer added, or null
     */
    const(ubyte)[] add(FileName filename, const(ubyte)[] buffer)
    {
        auto val = files.insert(filename.toString, buffer);
        return val == null ? null : val.value;
    }
}
