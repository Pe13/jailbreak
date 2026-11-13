#!/usr/bin/env python3
"""Find libraries that packages installed on the iPad link but the iPad does not have.

This catches what a scan of the debs cannot, such as a stock Procursus package
wanting a soname nothing installed provides. It lists the installed packages over
SSH, reads what each one links, and compares that with the library files present.

Locally built packages are looked up in the links.json from scan-deb-links.py.
Anything else is downloaded from Procursus and inspected, which takes a while on
the first package set. Read-only on the device.

    x11/tools/scan-deb-links.py --out /some/dir
    x11/tools/scan-device-links.py --links /some/dir/links.json
    x11/tools/scan-device-links.py --host 192.168.1.8 --links ... --out /some/dir

The address defaults to THEOS_DEVICE_IP in device.env at the repo root.

Only the first step needs the iPad. To download on a different network from it,
take a snapshot on the iPad's network and scan from that file later:

    x11/tools/scan-device-links.py --state /some/dir/device.json --snapshot-only
    x11/tools/scan-device-links.py --state /some/dir/device.json --links /some/dir/links.json
"""
import argparse
import collections
import concurrent.futures as cf
import json
import lzma
import os
import re
import subprocess
import sys
import tarfile
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OTOOL = os.environ.get("OTOOL", "/home/pi/cctools/bin/aarch64-apple-darwin-otool")
APT = "https://apt.procurs.us"
PACKAGES_URL = APT + "/dists/1900/main/binary-iphoneos-arm64/Packages.xz"
MACHO_MAGIC = (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
SYSTEM_PREFIXES = ("/System/", "/usr/lib/", "@loader_path", "@executable_path")
DEVICE_QUERY = (
    "export PATH=/var/jb/usr/bin:$PATH; "
    r"dpkg-query -W -f='P ${Package}\t${Version}\t${db:Status-Abbrev}\n'; "
    "find /var/jb/usr/lib /var/jb/lib /var/jb/usr/local/lib /var/jb/usr/libexec "
    "-name '*.dylib*' 2>/dev/null | sed 's#.*/#L #'"
)


def default_host():
    try:
        with open(os.path.join(ROOT, "device.env")) as f:
            m = re.search(r"^THEOS_DEVICE_IP=(\S+)", f.read(), re.M)
            return m.group(1) if m else None
    except OSError:
        return None


def fetch(url, dest):
    """curl, not urllib: apt.procurs.us answers urllib's default client with a 403."""
    subprocess.run(["curl", "-fsSL", "--max-time", "900", "-o", dest, url], check=True)


def device_state(host):
    ssh = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "root@" + host, DEVICE_QUERY]
    result = subprocess.run(ssh, capture_output=True, text=True)
    if result.returncode == 255:
        sys.exit("cannot reach root@%s: %s" % (host, result.stderr.strip()))
    installed, present = {}, set()
    for line in result.stdout.splitlines():
        if line.startswith("P "):
            name, version, status = line[2:].split("\t")[:3]
            if status.startswith("ii"):
                installed[name] = version
        elif line.startswith("L "):
            present.add(line[2:])
    return installed, present


def procursus_filenames(tmp):
    index = os.path.join(tmp, "Packages.xz")
    fetch(PACKAGES_URL, index)
    files = {}
    with lzma.open(index, "rt", errors="replace") as f:
        for block in f.read().split("\n\n"):
            meta = dict(re.findall(r"^([A-Za-z-]+): (.*)$", block, re.M))
            if meta.get("Package"):
                files[(meta["Package"], meta.get("Version"))] = meta.get("Filename")
    return files


def libs_of_remote_deb(filename):
    libs, shipped = set(), set()
    with tempfile.TemporaryDirectory(prefix="scan-device") as tmp:
        deb, target = os.path.join(tmp, "x.deb"), os.path.join(tmp, "macho")
        fetch(APT + "/" + filename, deb)
        tar = subprocess.Popen(["dpkg-deb", "--fsys-tarfile", deb], stdout=subprocess.PIPE)
        with tarfile.open(fileobj=tar.stdout, mode="r|") as archive:
            for entry in archive:
                if not entry.isfile():
                    continue
                member = archive.extractfile(entry)
                head = member.read(4)
                if head not in MACHO_MAGIC:
                    continue
                shipped.add(os.path.basename(entry.name))
                with open(target, "wb") as out:
                    out.write(head)
                    out.write(member.read())
                listing = subprocess.run([OTOOL, "-L", target], capture_output=True, text=True).stdout
                for line in listing.splitlines()[1:]:
                    name = line.strip().split(" ")[0]
                    if "(" in line and not name.startswith(SYSTEM_PREFIXES):
                        libs.add(os.path.basename(name))
        tar.wait()
    # otool also lists a library's own install name; a package provides what it ships.
    return libs - shipped


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--host", default=default_host(), help="device address (default: device.env)")
    ap.add_argument("--links", help="links.json from scan-deb-links.py --out")
    ap.add_argument("--out", help="directory for device-missing.json")
    ap.add_argument("--state", help="device snapshot file: read if it exists, otherwise written")
    ap.add_argument("--snapshot-only", action="store_true", help="save --state and stop")
    args = ap.parse_args()
    if args.snapshot_only and not args.state:
        ap.error("--snapshot-only needs --state")
    if not args.snapshot_only and not args.links:
        ap.error("--links is required unless --snapshot-only")

    if args.state and os.path.exists(args.state):
        with open(args.state) as f:
            saved = json.load(f)
        installed, present = saved["installed"], set(saved["present"])
    else:
        if not args.host:
            ap.error("no device address: pass --host or set THEOS_DEVICE_IP in device.env")
        installed, present = device_state(args.host)
        if args.state:
            with open(args.state, "w") as f:
                json.dump({"installed": installed, "present": sorted(present)}, f)
    if args.snapshot_only:
        print("saved %d installed packages to %s" % (len(installed), args.state))
        return
    print("installed %d | library names on device %d" % (len(installed), len(present)))
    with open(args.links) as f:
        local = {(d["pkg"], d["ver"]): set(d["libs"]) - set(d["ids"]) for d in json.load(f)}
    with tempfile.TemporaryDirectory(prefix="scan-device-index") as tmp:
        remote = procursus_filenames(tmp)

    def inspect(item):
        key = item
        if key in local:
            return key, "local", local[key]
        filename = remote.get(key)
        if not filename:
            return key, "unknown", set()
        try:
            return key, "procursus", libs_of_remote_deb(filename)
        except (subprocess.CalledProcessError, OSError, tarfile.TarError) as e:
            return key, "error: %s" % str(e)[:60], set()

    with cf.ThreadPoolExecutor(8) as pool:
        results = list(pool.map(inspect, installed.items()))
    print("sources:", dict(collections.Counter(r[1].split(":")[0] for r in results)))

    missing = collections.defaultdict(list)
    for (name, _version), source, libs in results:
        for lib in libs:
            if lib not in present:
                missing[lib].append("%s (%s)" % (name, source))
    print("libraries linked but absent on device: %d" % len(missing))
    for lib, users in sorted(missing.items(), key=lambda kv: -len(kv[1])):
        print("  %s: %s" % (lib, ", ".join(sorted(users))))

    unscanned = sorted(k[0] for k, source, _ in results if source == "unknown")
    if unscanned:
        print("not scanned, installed version in neither source (%d): %s"
              % (len(unscanned), " ".join(unscanned)))
    errors = sorted("%s: %s" % (k[0], s) for k, s, _ in results if s.startswith("error"))
    if errors:
        print("download or read errors (%d):\n  %s" % (len(errors), "\n  ".join(errors)))

    if args.out:
        os.makedirs(args.out, exist_ok=True)
        with open(os.path.join(args.out, "device-missing.json"), "w") as f:
            json.dump(missing, f, indent=1)


if __name__ == "__main__":
    main()
