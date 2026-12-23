#!/usr/bin/env python3
"""Find libraries that built debs link but do not declare.

apt only checks Depends:, so a package can install cleanly and still fail in dyld.
For the newest deb of each package in build_dist, this reads what its Mach-O files
link and reports every library that its dependency closure cannot provide ("->"), and every
one that only comes in through another dependency ("=>"). Both are to be fixed: a package
declares what it links itself (owner, 2026-12-18), so that a dependency can drop a library
without breaking it, and so that this report shows real gaps only.
Providers are the other built debs plus the Procursus Contents index.

Read-only: it changes nothing in the build tree or on the device.

    x11/tools/scan-deb-links.py
    x11/tools/scan-deb-links.py --only kwin,krita --out /some/dir

--out also writes links.json (the input of scan-device-links.py), links-gaps.json and
links-indirect.json.
"""
import argparse
import collections
import concurrent.futures as cf
import functools
import glob
import json
import lzma
import os
import re
import subprocess
import tarfile
import tempfile

PROCURSUS = os.environ.get("XIOS_PROCURSUS", "/home/pi/repos/Procursus-roothide")
DIST = PROCURSUS + "/build_dist/iphoneos-arm64-rootless/1900"
OTOOL = os.environ.get("OTOOL", "/home/pi/cctools/bin/aarch64-apple-darwin-otool")
APT = "https://apt.procurs.us"
PACKAGES_URL = APT + "/dists/1900/main/binary-iphoneos-arm64/Packages.xz"
CONTENTS_URL = APT + "/dists/1900/main/Contents-iphoneos-arm64.xz"
MACHO_MAGIC = (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
SYSTEM_PREFIXES = ("/System/", "/usr/lib/", "@loader_path", "@executable_path")
FIELD = re.compile(r"^([A-Za-z-]+): (.*(?:\n .*)*)", re.M)


def fields(text):
    return {k: v.replace("\n", " ") for k, v in FIELD.findall(text)}


def fetch(url, dest):
    """curl, not urllib: apt.procurs.us answers urllib's default client with a 403."""
    subprocess.run(["curl", "-fsSL", "--max-time", "180", "-o", dest, url], check=True)


def linked_libs(path):
    out = subprocess.run([OTOOL, "-L", path], capture_output=True, text=True).stdout
    libs = set()
    for line in out.splitlines()[1:]:
        if not line.startswith("\t"):  # a member of a static archive, another architecture
            continue
        name = line.strip().split(" ")[0]
        if "(" in line and not name.startswith(SYSTEM_PREFIXES):
            libs.add(os.path.basename(name))
    return libs


def scan_deb(path):
    meta = fields(subprocess.run(["dpkg-deb", "-f", path], capture_output=True, text=True).stdout)
    libs, ids = set(), set()
    tar = subprocess.Popen(["dpkg-deb", "--fsys-tarfile", path], stdout=subprocess.PIPE)
    with tempfile.TemporaryDirectory(prefix="scan-links") as tmp, \
            tarfile.open(fileobj=tar.stdout, mode="r|") as archive:
        target = os.path.join(tmp, "macho")
        for entry in archive:
            name = os.path.basename(entry.name)
            if entry.issym() and ".dylib" in name:
                ids.add(name)
            if not entry.isfile():
                continue
            member = archive.extractfile(entry)
            head = member.read(4)
            if head not in MACHO_MAGIC:
                continue
            if ".dylib" in name or name.endswith(".so"):
                ids.add(name)
            with open(target, "wb") as out:
                out.write(head)
                out.write(member.read())
            libs |= linked_libs(target)
    tar.wait()
    return {
        "pkg": meta["Package"],
        "ver": meta["Version"],
        "dep": meta.get("Depends", "") + "," + meta.get("Pre-Depends", ""),
        "prov": meta.get("Provides", ""),
        "libs": sorted(libs),
        "ids": sorted(ids),
        "path": path,
    }


def newer(a, b):
    if a == b:
        return 0
    return 1 if subprocess.run(["dpkg", "--compare-versions", a, "gt", b]).returncode == 0 else -1


def newest_only(debs):
    by_pkg = collections.defaultdict(list)
    for deb in debs:
        by_pkg[deb["pkg"]].append(deb)
    key = functools.cmp_to_key(newer)
    return [max(group, key=lambda d: key(d["ver"])) for group in by_pkg.values()]


def procursus_index(tmp):
    """Package -> Depends, and library file name -> packages shipping it."""
    depends, providers, provides = {}, collections.defaultdict(set), {}
    index, contents = os.path.join(tmp, "Packages.xz"), os.path.join(tmp, "Contents.xz")
    fetch(PACKAGES_URL, index)
    with lzma.open(index, "rt", errors="replace") as f:
        for block in f.read().split("\n\n"):
            meta = fields(block)
            if meta.get("Package"):
                depends[meta["Package"]] = meta.get("Depends", "")
                provides[meta["Package"]] = meta.get("Provides", "")
    try:
        fetch(CONTENTS_URL, contents)
        with lzma.open(contents, "rt", errors="replace") as f:
            for line in f:
                parts = line.rsplit(None, 1)
                if len(parts) == 2 and ".dylib" in parts[0]:
                    for owner in parts[1].split(","):
                        providers[os.path.basename(parts[0])].add(owner.split("/")[-1])
    except (subprocess.CalledProcessError, OSError) as e:
        print("warning: no Procursus Contents index, its libraries count as unknown:", e)
    return depends, providers, provides


def dependency_groups(depends):
    groups = []
    for group in depends.split(","):
        names = [a.strip().split(" ")[0].split(":")[0] for a in group.split("|") if a.strip()]
        if names:
            groups.append(names)
    return groups


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--dist", default=DIST, help="build_dist directory to scan")
    ap.add_argument("--only", default="", help="comma-separated packages to report (all are still scanned)")
    ap.add_argument("--out", help="directory for links.json and links-gaps.json")
    args = ap.parse_args()

    paths = [p for p in glob.glob(args.dist + "/**/*.deb", recursive=True) if "/work/" not in p]
    with cf.ThreadPoolExecutor(8) as pool:
        debs = newest_only(list(pool.map(scan_deb, paths)))
    by_pkg = {d["pkg"]: d for d in debs}

    providers = collections.defaultdict(set)
    for deb in debs:
        for lib in deb["ids"]:
            providers[lib].add(deb["pkg"])
    with tempfile.TemporaryDirectory(prefix="scan-links-index") as tmp:
        pro_depends, pro_providers, pro_provides = procursus_index(tmp)
    virtual = collections.defaultdict(set)  # name in a Provides: -> packages that have it
    for pkg, names in list(pro_provides.items()) + [(d["pkg"], d["prov"]) for d in debs]:
        for group in dependency_groups(names):
            for name in group:
                virtual[name].add(pkg)

    def named(depends):
        names = {n for group in dependency_groups(depends) for n in group}
        return names | {p for n in names for p in virtual.get(n, ())}

    def closure(name):
        seen, todo = set(), [name]
        while todo:
            pkg = todo.pop()
            if pkg in seen:
                continue
            seen.add(pkg)
            dep = by_pkg[pkg]["dep"] if pkg in by_pkg else pro_depends.get(pkg, "")
            todo += named(dep)
        return seen

    gaps, indirect, unknown = {}, {}, collections.Counter()
    for deb in debs:
        reachable = closure(deb["pkg"])
        direct = named(deb["dep"])
        missing, inherited = {}, {}
        for lib in deb["libs"]:
            if lib in deb["ids"]:
                continue
            owners = providers.get(lib, set()) | pro_providers.get(lib, set())
            if not owners:
                unknown[lib] += 1
                missing[lib] = []
            elif not owners & reachable:
                missing[lib] = sorted(owners)
            elif not owners & direct:
                inherited[lib] = sorted(owners & reachable)
        if missing:
            gaps[deb["pkg"]] = missing
        if inherited:
            indirect[deb["pkg"]] = inherited

    if args.out:
        os.makedirs(args.out, exist_ok=True)
        with open(os.path.join(args.out, "links.json"), "w") as f:
            json.dump(debs, f)
        with open(os.path.join(args.out, "links-gaps.json"), "w") as f:
            json.dump(gaps, f, indent=1)
        with open(os.path.join(args.out, "links-indirect.json"), "w") as f:
            json.dump(indirect, f, indent=1)

    only = {p for p in args.only.split(",") if p}
    undeclared = {k: {l: o for l, o in v.items() if o} for k, v in gaps.items()}
    undeclared = {k: v for k, v in undeclared.items() if v}
    print("debs %d | packages with undeclared libs %d, with libs from another dependency only %d"
          " | libs with no known provider %d" % (len(debs), len(undeclared), len(indirect), len(unknown)))
    for pkg in sorted(set(gaps) | set(indirect)):
        if only and pkg not in only:
            continue
        for lib, owners in sorted(indirect.get(pkg, {}).items()):
            print("  %s: %s => %s" % (pkg, lib, ", ".join(owners)))
        for lib, owners in sorted(gaps.get(pkg, {}).items()):
            print("  %s: %s -> %s" % (pkg, lib, ", ".join(owners) or "NO KNOWN PROVIDER"))


if __name__ == "__main__":
    main()
