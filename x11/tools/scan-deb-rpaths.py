#!/usr/bin/env python3
"""List LC_RPATH entries in built debs that point outside the device's prefix.

An rpath such as /home/pi/repos/Procursus-roothide/build_base/... leaks the build
host's layout into a shipped binary, and on the iPad it is a dead directory that dyld
tries for every @rpath library the binary loads. Allowed: anything under the prefix
(/var/jb), the device's own /usr/lib and /System (Swift's /usr/lib/swift), @loader_path
and @executable_path. PACK in Procursus warns about the same set when it builds a deb.

Read-only. Scans the newest deb of each package in build_dist (or the debs given):

    x11/tools/scan-deb-rpaths.py                       # summary per package
    x11/tools/scan-deb-rpaths.py -v                    # every file and rpath
    x11/tools/scan-deb-rpaths.py path/to/a.deb ...     # just these debs

Exit status 1 when any bad rpath is found.
"""
import argparse
import collections
import concurrent.futures as cf
import functools
import glob
import os
import struct
import subprocess
import sys
import tarfile

DIST = os.environ.get("XIOS_PROCURSUS", "/home/pi/repos/Procursus-roothide") + "/build_dist/iphoneos-arm64-rootless/1900"
PREFIX = "/var/jb"
ALLOWED = (PREFIX + "/", "/usr/lib/", "/System/", "@")
LC_RPATH = 0x8000001C


def thin_rpaths(data, off):
    magic = struct.unpack_from("<I", data, off)[0]
    if magic not in (0xFEEDFACF, 0xFEEDFACE):
        return []
    ncmds = struct.unpack_from("<I", data, off + 16)[0]
    pos = off + (32 if magic == 0xFEEDFACF else 28)
    out = []
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, pos)
        if cmd == LC_RPATH:
            start = pos + struct.unpack_from("<I", data, pos + 8)[0]
            out.append(data[start:pos + size].split(b"\0", 1)[0].decode(errors="replace"))
        pos += size
    return out


def rpaths(data):
    """All LC_RPATH strings of a thin or fat Mach-O, [] for anything else."""
    if len(data) < 32:
        return []
    if data[:4] == b"\xca\xfe\xba\xbe":
        nfat = struct.unpack_from(">I", data, 4)[0]
        if not 0 < nfat < 16:  # Java class files share the magic
            return []
        seen = []
        for i in range(nfat):
            off = struct.unpack_from(">I", data, 8 + i * 20 + 8)[0]
            for r in thin_rpaths(data, off):
                if r not in seen:
                    seen.append(r)
        return seen
    return thin_rpaths(data, 0)


def bad(rpath):
    return not rpath.startswith(ALLOWED)


def scan_deb(path):
    pkg, ver = subprocess.run(["dpkg-deb", "-f", path, "Package", "Version"],
                              capture_output=True, text=True).stdout.split("\n")[:2]
    found = []
    tar = subprocess.Popen(["dpkg-deb", "--fsys-tarfile", path], stdout=subprocess.PIPE)
    with tarfile.open(fileobj=tar.stdout, mode="r|") as archive:
        for entry in archive:
            if not entry.isfile():
                continue
            member = archive.extractfile(entry)
            head = member.read(4)
            if head not in (b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
                continue
            data = head + member.read()
            for r in rpaths(data):
                if bad(r):
                    found.append((entry.name.lstrip("."), r))
    tar.wait()
    return {"pkg": pkg.split(": ", 1)[-1], "ver": ver.split(": ", 1)[-1], "path": path, "bad": found}


def newer(a, b):
    if a == b:
        return 0
    return 1 if subprocess.run(["dpkg", "--compare-versions", a, "gt", b]).returncode == 0 else -1


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("debs", nargs="*", help="debs to scan (default: newest of each package in --dist)")
    ap.add_argument("--dist", default=DIST)
    ap.add_argument("-v", "--verbose", action="store_true")
    args = ap.parse_args()

    paths = args.debs or [p for p in glob.glob(args.dist + "/**/*.deb", recursive=True) if "/work/" not in p]
    with cf.ThreadPoolExecutor(8) as pool:
        debs = list(pool.map(scan_deb, paths))
    if not args.debs:
        by_pkg = collections.defaultdict(list)
        for d in debs:
            by_pkg[d["pkg"]].append(d)
        key = functools.cmp_to_key(newer)
        debs = [max(g, key=lambda d: key(d["ver"])) for g in by_pkg.values()]

    hits = sorted((d for d in debs if d["bad"]), key=lambda d: d["pkg"])
    files = 0
    for d in hits:
        nfiles = len({f for f, _ in d["bad"]})
        files += nfiles
        print(f"{d['pkg']} {d['ver']}: {nfiles} files, {len(d['bad'])} rpaths")
        if args.verbose:
            for f, r in d["bad"]:
                print(f"    {f}: {r}")
    print(f"{len(hits)} of {len(debs)} debs, {files} Mach-O files carry an rpath outside {PREFIX}",
          file=sys.stderr)
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
