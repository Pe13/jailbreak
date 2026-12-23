#!/usr/bin/env python3
"""Local LAN APT repository server for packages built with Procursus.

Serves packages directly to iOS devices (Sileo, Zebra, apt-get) over the local network
without requiring manual SCP or manual dpkg installation.

Features:
  - Automatically discovers .deb packages in Procursus build_dist/ (and extra dirs).
  - Zero-copy symlinking of .deb files into the repository root.
  - Generates standard APT metadata: Packages, Packages.gz, and Release.
  - Built-in multi-threaded HTTP server supporting HTTP Range requests (206 Partial Content).
  - Live auto-reloading: watches for newly built .deb files and updates the index automatically.
  - One-command device pairing: automatically configures /var/jb/etc/apt/sources.list.d/ on the iPad over SSH.

Usage:
  bin/serve-lan-repo.py [options]

Examples:
  # Start LAN repo server on default port (auto-detects Procursus build_dist)
  bin/serve-lan-repo.py

  # Start server and automatically add the repo to the iPad (root@192.168.1.8)
  bin/serve-lan-repo.py --device 192.168.1.8

  # Specify a custom Procursus path and custom port
  bin/serve-lan-repo.py --procursus /path/to/Procursus --port 8080

  # Inspect discovered packages without starting the server
  bin/serve-lan-repo.py --status
"""

from __future__ import annotations

import argparse
import concurrent.futures
import email.utils
import gzip
import hashlib
import json
import http.server
import os
import pathlib
import re
import shutil
import signal
import socket
import subprocess
import tarfile
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple


# hashlib drops the GIL while hashing, so threads run these on separate cores.
HASH_ALGORITHMS = ("md5", "sha1", "sha256")
HASH_CHUNK_SIZE = 1024 * 1024
# Below this, starting threads costs more than they save.
THREADED_HASH_MIN_SIZE = 8 * 1024 * 1024
INDEX_WORKERS = os.cpu_count() or 4
# Builds run at this niceness here. Any lower priority and hashing a large deb takes minutes.
SERVER_NICENESS = -4


def raise_priority() -> None:
    """Undo the niceness a background start adds: zsh's BG_NICE puts `&` jobs at +5.

    Threads inherit this on Linux, so it has to run before any are started.
    """
    for niceness in (SERVER_NICENESS, 0):
        if os.getpriority(os.PRIO_PROCESS, 0) <= niceness:
            return
        try:
            os.setpriority(os.PRIO_PROCESS, 0, niceness)
            return
        except OSError:
            pass


def get_lan_ip(target_ip: str = "192.168.1.8") -> str:
    """Determine the host's LAN IP address by querying route to target IP or default gateway."""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.settimeout(0.5)
        s.connect((target_ip, 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        pass

    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.settimeout(0.5)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def write_atomic(path: Path, data: bytes) -> None:
    """Replace a file in one step, so a client never reads a half-written index."""
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_bytes(data)
    os.replace(tmp, path)


def hash_fd(fd: int, algorithm: str) -> Tuple[int, str]:
    """Return (bytes read, hex digest) of an open file, without moving its shared offset."""
    digest = hashlib.new(algorithm)
    offset = 0
    while chunk := os.pread(fd, HASH_CHUNK_SIZE, offset):
        digest.update(chunk)
        offset += len(chunk)
    return offset, digest.hexdigest()


def file_checksums(path: Path) -> Tuple[int, str, str, str]:
    """Return (size, md5, sha1, sha256) of a file."""
    fd = os.open(path, os.O_RDONLY)
    try:
        if os.fstat(fd).st_size < THREADED_HASH_MIN_SIZE:
            results = [hash_fd(fd, a) for a in HASH_ALGORITHMS]
        else:
            with concurrent.futures.ThreadPoolExecutor(len(HASH_ALGORITHMS)) as pool:
                results = list(pool.map(lambda a: hash_fd(fd, a), HASH_ALGORITHMS))
    finally:
        os.close(fd)

    # The hashes read the file separately, so a concurrent write can leave them disagreeing.
    sizes = {size for size, _ in results}
    if len(sizes) != 1:
        raise OSError(f"{path} changed while being hashed")
    return sizes.pop(), results[0][1], results[1][1], results[2][1]


def deb_is_complete(deb_path: Path) -> bool:
    """True when the deb's ar archive is whole: a data.tar member, and members that end exactly
    at the end of the file.

    dpkg-deb writes the ar header and control.tar first, then compresses the payload (seconds for
    a large package) and only then appends data.tar. During that pause the file is a valid-looking
    2 KB deb whose control parses, so neither the mtime nor `dpkg-deb -f` can tell it is unfinished.
    Raises OSError when the file can't be read.
    """
    try:
        with open(deb_path, "rb") as f:
            size = os.fstat(f.fileno()).st_size
            if f.read(8) != b"!<arch>\n":
                return False
            pos, has_data = 8, False
            while pos < size:
                f.seek(pos)
                header = f.read(60)
                if len(header) != 60:
                    return False
                name = header[:16].decode("ascii", "replace").strip()
                member_size = int(header[48:58].decode("ascii").strip() or "-1")
                if member_size < 0:
                    return False
                has_data = has_data or name.startswith("data.tar")
                pos += 60 + member_size + (member_size & 1)
            return has_data and pos == size
    except ValueError:
        return False


def get_deb_control_fields(deb_path: Path) -> Optional[Tuple[str, Dict[str, str]]]:
    """Extract debian control file from a .deb package.
    Returns (raw_control_text, parsed_dict) or None on failure.
    """
    try:
        res = subprocess.run(
            ["dpkg-deb", "-f", str(deb_path)],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=True,
        )
        raw_text = res.stdout.strip()
        if not raw_text:
            return None

        fields: Dict[str, str] = {}
        curr_key = None
        for line in raw_text.splitlines():
            if line.startswith(" ") or line.startswith("\t"):
                if curr_key:
                    fields[curr_key] += "\n" + line
            elif ":" in line:
                key, val = line.split(":", 1)
                curr_key = key.strip()
                fields[curr_key] = val.strip()

        return raw_text, fields
    except Exception:
        return None


def get_deb_changelog(deb_path: Path) -> str:
    """Return the text of share/doc/<pkg>/changelog.Debian.gz inside a deb, or "" when it has none.

    The deb's data member is streamed and the read stops at the first match.
    """
    proc = subprocess.Popen(["dpkg-deb", "--fsys-tarfile", str(deb_path)],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    try:
        with tarfile.open(fileobj=proc.stdout, mode="r|") as tar:
            for member in tar:
                name = member.name.lstrip("./")
                if (member.isfile() and name.endswith("/changelog.Debian.gz")
                        and "/share/doc/" in "/" + name):
                    data = tar.extractfile(member).read()
                    return gzip.decompress(data).decode("utf-8", "replace")
    except (tarfile.TarError, OSError, EOFError):
        pass
    finally:
        proc.kill()
        proc.wait()
        if proc.stdout:
            proc.stdout.close()
    return ""


def parse_debian_changelog(text: str) -> List[dict]:
    """Parse a Debian changelog into [{"version", "date", "notes"}], newest first.

    Notes are Markdown: a "  * item" line becomes "- item", and the indented lines that follow
    it are joined onto the item.
    """
    entries: List[dict] = []
    cur: Optional[dict] = None
    for line in text.splitlines():
        m = re.match(r"^\S+ \(([^)]+)\)", line)
        if m and not line.startswith(" "):
            cur = {"version": m.group(1), "date": "", "lines": []}
            entries.append(cur)
        elif cur is None:
            continue
        elif line.startswith(" -- "):
            when = line.split("  ", 1)[1].strip() if "  " in line else ""
            try:
                cur["date"] = email.utils.parsedate_to_datetime(when).strftime("%Y-%m-%d")
            except (TypeError, ValueError):
                cur["date"] = ""
            cur = None
        else:
            cur["lines"].append(line)
    for entry in entries:
        out: List[str] = []
        for line in entry.pop("lines"):
            stripped = line.strip()
            if not stripped:
                continue
            if stripped.startswith("* "):
                out.append("- " + stripped[2:])
            elif out and out[-1].startswith("- "):
                out[-1] += " " + stripped
            else:
                out.append(stripped)
        entry["notes"] = "\n".join(out)
    return entries


def dpkg_version_gt(a: str, b: str) -> bool:
    """True when Debian version a is newer than b (asks dpkg, which knows the rules)."""
    return subprocess.run(["dpkg", "--compare-versions", a, "gt", b]).returncode == 0


def sileo_depiction(pkg: str, fields: Dict[str, str], changelog: List[dict]) -> dict:
    """A native Sileo depiction: a Details tab and, when there is one, a Changelog tab."""
    desc = fields.get("Description", "").split("\n")
    short = desc[0].strip()
    long_text = "\n".join("" if l.strip() == "." else l[1:] if l.startswith(" ") else l
                          for l in desc[1:]).strip()
    details: List[dict] = []
    if short:
        details.append({"class": "DepictionSubheaderView", "title": short, "useBoldText": True})
    if long_text:
        details += [{"class": "DepictionHeaderView", "title": "Description"},
                    {"class": "DepictionSeparatorView"},
                    {"class": "DepictionMarkdownView", "markdown": long_text, "useSpacing": True}]
    details += [{"class": "DepictionSeparatorView"},
                {"class": "DepictionHeaderView", "title": "Information"},
                {"class": "DepictionTableTextView", "title": "Package", "text": pkg},
                {"class": "DepictionTableTextView", "title": "Version", "text": fields.get("Version", "")}]
    tabs = [{"class": "DepictionStackView", "tabname": "Details", "views": details}]
    if changelog:
        views: List[dict] = []
        for i, entry in enumerate(changelog):
            if i:
                views.append({"class": "DepictionSeparatorView"})
            views.append({"class": "DepictionLayerView", "views": [
                {"class": "DepictionLabelView", "text": f"{pkg} {entry['version']}",
                 "fontWeight": "bold", "fontSize": 16},
                {"class": "DepictionLabelView", "text": entry["date"], "fontWeight": "semibold",
                 "fontSize": 16, "textColor": "#696969", "alignment": 2}]})
            views.append({"class": "DepictionMarkdownView", "markdown": entry["notes"],
                          "useSpacing": True})
        tabs.append({"class": "DepictionStackView", "tabname": "Changelog", "views": views})
    return {"class": "DepictionTabView", "minVersion": "0.4", "tabs": tabs}


class LanRepoBuilder:
    def __init__(
        self,
        repo_dir: Path,
        source_dirs: List[Path],
        repo_name: str = "Local Procursus LAN Repo",
        origin: str = "LAN Procursus",
        scheme: str = "rootless",
        verbose: bool = False,
    ):
        self.repo_dir = repo_dir.resolve()
        self.debs_dir = self.repo_dir / "debs"
        self.source_dirs = [d.resolve() for d in source_dirs if d.is_dir()]
        self.repo_name = repo_name
        self.origin = origin
        self.scheme = scheme.lower()
        self.verbose = verbose
        # Public URL of the repo ("http://ip:port/"): set before build() to emit SileoDepiction fields.
        self.depiction_base = ""
        self.depictions_dir = self.repo_dir / "depictions"
        self.packages_file = self.repo_dir / "Packages"
        self.packages_gz_file = self.repo_dir / "Packages.gz"
        self.release_file = self.repo_dir / "Release"
        self.icon_file = self.repo_dir / "CydiaIcon.png"
        self._lock = threading.Lock()
        # Hashing every deb on each change means gigabytes of reads while clients are downloading.
        # An entry stays valid while the file's size and mtime are unchanged.
        self.cache_file = self.repo_dir / ".index-cache.json"
        self._cache: Dict[str, dict] = {}
        # Debs the last build found but could not index: path -> ((size, mtime) then, reason,
        # time of the next retry). Reasons: "unsettled" (written too recently, retried once it
        # settles) or why it was unreadable (retried when it changes, and also on a growing delay,
        # because a read can fail for reasons outside the file, such as fork failing under load).
        # So a deb skipped once is never left out for good.
        self.pending: Dict[str, Tuple[Tuple[int, float], str, float]] = {}
        self._failures: Dict[str, int] = {}
        self._unreadable_reason: Dict[str, str] = {}
        try:
            self._cache = json.loads(self.cache_file.read_text())
        except (OSError, ValueError):
            pass

    def cached_entry(self, deb_path: Path, st: os.stat_result) -> Optional[dict]:
        """Return the cached entry of a deb if the file has not changed since."""
        entry = self._cache.get(str(deb_path))
        if entry and entry["size"] == st.st_size and entry["mtime_ns"] == st.st_mtime_ns:
            return entry
        return None

    def load_entries(self, debs: List[Path], settle: float) -> Dict[Path, Optional[dict]]:
        """Return the entries of the debs, reading the changed ones in parallel.

        A changed deb written less than `settle` seconds ago may be incomplete, so it is left out.
        The value is None for a deb that could not be read.
        """
        entries: Dict[Path, Optional[dict]] = {}
        changed: List[Path] = []
        now = time.time()
        for deb_path in debs:
            try:
                st = deb_path.stat()
            except OSError:
                continue
            entry = self.cached_entry(deb_path, st)
            if entry:
                entries[deb_path] = entry
            elif not 0 <= now - st.st_mtime < settle:
                changed.append(deb_path)

        def load(deb_path: Path) -> Tuple[Path, Optional[dict]]:
            try:
                return deb_path, self.deb_entry(deb_path)
            except OSError:
                # A build replaced this deb while the index was being generated.
                return deb_path, None

        if changed:
            with concurrent.futures.ThreadPoolExecutor(INDEX_WORKERS) as pool:
                entries.update(pool.map(load, changed))

        # Entries cached before changelogs were read lack the field: read just that.
        stale = [(p, e) for p, e in entries.items() if e and "changelog" not in e]
        if stale:
            def add_changelog(item):
                deb_path, entry = item
                entry["changelog"] = get_deb_changelog(deb_path)
            with concurrent.futures.ThreadPoolExecutor(INDEX_WORKERS) as pool:
                list(pool.map(add_changelog, stale))
        return entries

    def deb_entry(self, deb_path: Path) -> Optional[dict]:
        """Return the control text, fields and checksums of a deb, reusing the cached ones."""
        st = deb_path.stat()
        key = str(deb_path)
        entry = self.cached_entry(deb_path, st)
        if entry:
            return entry
        try:
            complete = deb_is_complete(deb_path)
        except OSError as e:
            self._unreadable_reason[key] = f"can't read: {e.strerror}"
            return None
        if not complete:
            self._unreadable_reason[key] = "incomplete ar archive"
            return None
        parsed = get_deb_control_fields(deb_path)
        if not parsed:
            self._unreadable_reason[key] = "dpkg-deb -f failed"
            return None
        raw_ctrl, fields = parsed
        size, md5, sha1, sha256 = file_checksums(deb_path)
        after = deb_path.stat()
        if (after.st_size, after.st_mtime_ns) != (st.st_size, st.st_mtime_ns):
            # Rewritten while it was being read: the checksums may mix two versions.
            self._unreadable_reason[key] = "changed while being read"
            return None
        entry = {"size": st.st_size, "mtime_ns": st.st_mtime_ns, "raw": raw_ctrl, "fields": fields,
                 "file_size": size, "md5": md5, "sha1": sha1, "sha256": sha256,
                 "changelog": get_deb_changelog(deb_path)}
        self._cache[key] = entry
        return entry

    def is_deb_allowed(self, path: Path, source_dir: Path) -> bool:
        """Check if a deb file matches the target scheme (e.g. rootless)."""
        try:
            rel_parts = path.relative_to(source_dir).parts
        except ValueError:
            rel_parts = (path.name,)

        if self.scheme == "rootless":
            # Reject if any subfolder under build_dist is roothide (e.g. iphoneos-arm64-roothide)
            if any("roothide" in p.lower() for p in rel_parts):
                return False
            # Reject roothide arm64e architecture packages or .roothide suffixes
            if path.name.endswith("_iphoneos-arm64e.deb") or "roothide" in path.name.lower():
                return False
            # Reject rootful packages (_iphoneos-arm.deb)
            if path.name.endswith("_iphoneos-arm.deb") and not path.name.endswith("_iphoneos-arm64.deb") and not path.name.endswith("_iphoneos-arm64e.deb"):
                return False

        elif self.scheme == "rootful":
            if any("roothide" in p.lower() or "rootless" in p.lower() for p in rel_parts):
                return False
            if path.name.endswith("_iphoneos-arm64e.deb") or path.name.endswith("_iphoneos-arm64.deb"):
                return False

        return True

    def scan_debs(self) -> List[Path]:
        """Find all .deb files in all configured source directories matching scheme."""
        seen_names: Set[str] = set()
        debs: List[Path] = []

        for s_dir in self.source_dirs:
            for root, dirs, files in os.walk(s_dir):
                # Prune roothide directories from walk if rootless
                if self.scheme == "rootless":
                    dirs[:] = [d for d in dirs if "roothide" not in d.lower()]
                elif self.scheme == "rootful":
                    dirs[:] = [d for d in dirs if "roothide" not in d.lower() and "rootless" not in d.lower()]

                for f in files:
                    if f.endswith(".deb") and not f.startswith("."):
                        p = Path(root) / f
                        if p.is_file() and self.is_deb_allowed(p, s_dir):
                            debs.append(p)

        # Sort by mtime descending so newer packages take precedence if names collide
        debs.sort(key=lambda p: p.stat().st_mtime, reverse=True)
        unique_debs: List[Path] = []
        for p in debs:
            if p.name not in seen_names:
                seen_names.add(p.name)
                unique_debs.append(p)

        unique_debs.sort(key=lambda p: p.name.lower())
        return unique_debs

    def get_fingerprint(self) -> Dict[str, Tuple[int, float]]:
        """Return fingerprint dictionary of discovered .deb files {path_str: (size, mtime)}."""
        fp: Dict[str, Tuple[int, float]] = {}
        for s_dir in self.source_dirs:
            for root, dirs, files in os.walk(s_dir):
                if self.scheme == "rootless":
                    dirs[:] = [d for d in dirs if "roothide" not in d.lower()]
                elif self.scheme == "rootful":
                    dirs[:] = [d for d in dirs if "roothide" not in d.lower() and "rootless" not in d.lower()]

                for f in files:
                    if f.endswith(".deb") and not f.startswith("."):
                        p = Path(root) / f
                        if self.is_deb_allowed(p, s_dir):
                            try:
                                st = p.stat()
                                fp[str(p)] = (st.st_size, st.st_mtime)
                            except OSError:
                                pass
        return fp

    def build(self, settle: float = 0.0) -> int:
        """Regenerate repository files (Packages, Packages.gz, Release, debs symlinks).
        Changed debs written less than `settle` seconds ago are left out.
        Returns the number of indexed packages.
        """
        with self._lock:
            self.repo_dir.mkdir(parents=True, exist_ok=True)
            self.debs_dir.mkdir(parents=True, exist_ok=True)

            discovered_debs = self.scan_debs()
            entries = self.load_entries(discovered_debs, settle)
            pending: Dict[str, Tuple[Tuple[int, float], str, float]] = {}
            now = time.time()
            for deb_path in discovered_debs:
                key = str(deb_path)
                if entries.get(deb_path):
                    self._failures.pop(key, None)
                    continue
                try:
                    st = deb_path.stat()
                except OSError:
                    continue
                if deb_path in entries:
                    reason = self._unreadable_reason.pop(key, "unreadable")
                    failures = self._failures.get(key, 0) + 1
                    self._failures[key] = failures
                    retry_at = now + min(15 * 2 ** (failures - 1), 600)
                    print(f"Not indexed yet ({reason}, try {failures}): {deb_path.name}",
                          file=sys.stderr, flush=True)
                else:
                    reason, retry_at = "unsettled", now
                    if self.verbose:
                        print(f"Not indexed yet (unsettled): {deb_path.name}", file=sys.stderr)
                pending[key] = ((st.st_size, st.st_mtime), reason, retry_at)
            self.pending = pending

            package_stanzas: List[str] = []
            depiction_ids: Set[str] = set()
            newest: Dict[str, Tuple[str, Dict[str, str], str]] = {}
            if self.scheme == "rootless":
                architectures: Set[str] = {"iphoneos-arm64", "all"}
            elif self.scheme == "rootful":
                architectures: Set[str] = {"iphoneos-arm", "all"}
            else:
                architectures: Set[str] = {"iphoneos-arm64", "iphoneos-arm", "all"}

            for deb_path in discovered_debs:
                if deb_path not in entries:
                    continue
                entry = entries[deb_path]
                if not entry:
                    if self.verbose:
                        print(f"Warning: Failed to parse control from {deb_path}", file=sys.stderr)
                    continue

                raw_ctrl, fields = entry["raw"], entry["fields"]
                arch = fields.get("Architecture", "iphoneos-arm64")

                # If rootless scheme, double-check architecture
                if self.scheme == "rootless":
                    if arch == "iphoneos-arm64e":
                        if self.verbose:
                            print(f"Skipping roothide package ({arch}): {deb_path.name}")
                        continue
                    if arch not in ("iphoneos-arm64", "all"):
                        if self.verbose:
                            print(f"Skipping non-rootless package ({arch}): {deb_path.name}")
                        continue

                architectures.add(arch)

                # Symlink deb into debs_dir
                # A link is only replaced when it changes, and in one step: a download that arrives
                # during a rebuild must never find the file missing.
                symlink_target = self.debs_dir / deb_path.name
                if not (symlink_target.is_symlink() and os.readlink(symlink_target) == str(deb_path)):
                    tmp_link = self.debs_dir / (deb_path.name + ".tmp")
                    try:
                        if tmp_link.is_symlink() or tmp_link.exists():
                            tmp_link.unlink()
                        tmp_link.symlink_to(deb_path)
                        os.replace(tmp_link, symlink_target)
                    except OSError:
                        # Fallback to copy if filesystem does not support symlinks
                        shutil.copy2(deb_path, symlink_target)

                size, md5, sha1, sha256 = entry["file_size"], entry["md5"], entry["sha1"], entry["sha256"]

                # Stanza in flat repository points to debs/<filename>
                stanza_lines = [raw_ctrl]
                stanza_lines.append(f"Filename: debs/{deb_path.name}")
                stanza_lines.append(f"Size: {size}")
                stanza_lines.append(f"MD5sum: {md5}")
                stanza_lines.append(f"SHA1: {sha1}")
                stanza_lines.append(f"SHA256: {sha256}")

                if self.depiction_base:
                    pkg_id = fields.get("Package", "")
                    # Several versions can be indexed: the depiction file is the newest one's.
                    ver = fields.get("Version", "")
                    if pkg_id not in newest or dpkg_version_gt(ver, newest[pkg_id][0]):
                        newest[pkg_id] = (ver, fields, entry.get("changelog", ""))
                    depiction_ids.add(pkg_id)
                    stanza_lines.append(f"SileoDepiction: {self.depiction_base}depictions/{pkg_id}.json")

                package_stanzas.append("\n".join(stanza_lines))

            # 1. Write Packages
            packages_content = ("\n\n".join(package_stanzas) + "\n").encode("utf-8")
            write_atomic(self.packages_file, packages_content)

            # 2. Write Packages.gz
            packages_gz_content = gzip.compress(packages_content, mtime=0)
            write_atomic(self.packages_gz_file, packages_gz_content)

            # 3. Write Release
            pkg_size = len(packages_content)
            pkg_md5 = hashlib.md5(packages_content).hexdigest()
            pkg_sha1 = hashlib.sha1(packages_content).hexdigest()
            pkg_sha256 = hashlib.sha256(packages_content).hexdigest()

            gz_size = len(packages_gz_content)
            gz_md5 = hashlib.md5(packages_gz_content).hexdigest()
            gz_sha1 = hashlib.sha1(packages_gz_content).hexdigest()
            gz_sha256 = hashlib.sha256(packages_gz_content).hexdigest()

            archs_str = " ".join(sorted(architectures))
            date_str = email.utils.formatdate(usegmt=True)

            release_lines = [
                f"Origin: {self.origin}",
                f"Label: {self.repo_name}",
                f"Suite: stable",
                f"Version: 1.0",
                f"Codename: ios",
                f"Architectures: {archs_str}",
                f"Components: main",
                f"Description: {self.repo_name}",
                f"Date: {date_str}",
                "MD5Sum:",
                f" {pkg_md5} {pkg_size} Packages",
                f" {gz_md5} {gz_size} Packages.gz",
                "SHA1:",
                f" {pkg_sha1} {pkg_size} Packages",
                f" {gz_sha1} {gz_size} Packages.gz",
                "SHA256:",
                f" {pkg_sha256} {pkg_size} Packages",
                f" {gz_sha256} {gz_size} Packages.gz",
            ]
            write_atomic(self.release_file, ("\n".join(release_lines) + "\n").encode("utf-8"))

            # Clean up stale symlinks in debs/. This has to follow the index that stops listing
            # them, or a client still reading the old index gets a 404.
            current_deb_names = {p.name for p in discovered_debs}
            for existing in self.debs_dir.iterdir():
                if existing.is_symlink() or existing.is_file():
                    if existing.name not in current_deb_names:
                        try:
                            existing.unlink()
                        except OSError:
                            pass

            if depiction_ids:
                self.depictions_dir.mkdir(parents=True, exist_ok=True)
            for pkg_id, (_, pkg_fields, changelog_text) in newest.items():
                depiction = sileo_depiction(pkg_id, pkg_fields, parse_debian_changelog(changelog_text))
                write_atomic(self.depictions_dir / f"{pkg_id}.json",
                             json.dumps(depiction, indent=2).encode("utf-8"))
            if self.depictions_dir.is_dir():
                for existing in self.depictions_dir.glob("*.json"):
                    if existing.stem not in depiction_ids:
                        try:
                            existing.unlink()
                        except OSError:
                            pass

            live = {str(d) for d in discovered_debs}
            self._cache = {k: v for k, v in self._cache.items() if k in live}
            try:
                write_atomic(self.cache_file, json.dumps(self._cache).encode("utf-8"))
            except OSError:
                pass

            # 4. Link or provide icon
            if not self.icon_file.exists():
                src_icon = Path(__file__).resolve().parent.parent / "repo/CydiaIcon.png"
                if src_icon.is_file():
                    try:
                        self.icon_file.symlink_to(src_icon)
                    except OSError:
                        shutil.copy2(src_icon, self.icon_file)

            return len(package_stanzas)


class LanRepoHandler(http.server.SimpleHTTPRequestHandler):
    """HTTP Request Handler supporting Range requests and proper MIME types for APT."""

    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".deb": "application/vnd.debian.binary-package",
        ".gz": "application/x-gzip",
        "": "text/plain",
    }

    def log_message(self, format: str, *args):
        client_ip = self.client_address[0]
        msg = format % args
        # Pretty print access log
        print(f"[{datetime.now().strftime('%H:%M:%S')}] {client_ip} - {msg}")

    def end_headers(self):
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-cache, no-store, must-revalidate")
        super().end_headers()

    def handle_one_request(self):
        # A client dropping a download is routine, not a server error.
        try:
            super().handle_one_request()
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True

    def do_GET(self):
        range_header = self.headers.get("Range")
        if not range_header or not range_header.startswith("bytes="):
            return super().do_GET()

        path = self.translate_path(self.path)
        if not os.path.isfile(path):
            return super().do_GET()

        file_size = os.path.getsize(path)
        try:
            range_val = range_header.split("bytes=", 1)[1].strip()
            parts = range_val.split("-")
            start = int(parts[0]) if parts[0] else 0
            end = int(parts[1]) if parts[1] else (file_size - 1)
            if start >= file_size or end >= file_size or start > end:
                self.send_error(416, "Requested Range Not Satisfiable")
                return
        except Exception:
            return super().do_GET()

        length = end - start + 1
        self.send_response(206)
        ctype = self.guess_type(path)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Range", f"bytes {start}-{end}/{file_size}")
        self.send_header("Content-Length", str(length))
        self.send_header("Last-Modified", self.date_time_string(int(os.path.getmtime(path))))
        self.end_headers()

        with open(path, "rb") as f:
            f.seek(start)
            remaining = length
            chunk_size = 64 * 1024
            while remaining > 0:
                read_size = min(chunk_size, remaining)
                chunk = f.read(read_size)
                if not chunk:
                    break
                try:
                    self.wfile.write(chunk)
                except (BrokenPipeError, ConnectionResetError):
                    break
                remaining -= len(chunk)


class LanRepoServer(http.server.ThreadingHTTPServer):
    # The default backlog of 5 drops connections when a package manager opens many at once.
    request_queue_size = 128
    daemon_threads = True


class LanRepoWatcher(threading.Thread):
    """Background watcher that detects new or modified .deb files and rebuilds the repo index."""

    def __init__(self, builder: LanRepoBuilder, interval: float = 2.0):
        super().__init__(daemon=True)
        self.builder = builder
        self.interval = interval
        self.last_fp = builder.get_fingerprint()
        self.running = True

    def settled_fingerprint(self, raw: Dict[str, Tuple[int, float]]) -> Dict[str, Tuple[int, float]]:
        """Return the fingerprint with the debs still being written held at their last state.

        This is per deb so that a batch build, which is always writing some deb, cannot keep
        postponing the index of the ones it has finished.
        """
        settled: Dict[str, Tuple[int, float]] = {}
        now = time.time()
        for path, state in raw.items():
            if not 0 <= now - state[1] < self.interval:
                settled[path] = state
            elif path in self.last_fp:
                settled[path] = self.last_fp[path]
        return settled

    def pending_ready(self, raw: Dict[str, Tuple[int, float]]) -> bool:
        """True when a deb the last build skipped is worth another try: it was skipped for being too
        new and is now settled, or it was unreadable and has changed since or its retry delay
        (15 s, doubling up to 10 min) has passed. The delay keeps a deb that stays broken from
        making the index rebuild every few seconds."""
        now = time.time()
        for path, (state, reason, retry_at) in self.builder.pending.items():
            current = raw.get(path)
            if current is None:
                continue  # removed: the fingerprint comparison covers it
            settled = not 0 <= now - current[1] < self.interval
            if reason == "unsettled":
                if settled:
                    return True
            elif settled and (current != state or now >= retry_at):
                return True
        return False

    def run(self):
        while self.running:
            time.sleep(self.interval)
            try:
                raw_fp = self.builder.get_fingerprint()
                current_fp = self.settled_fingerprint(raw_fp)
                if current_fp != self.last_fp or self.pending_ready(raw_fp):
                    added = len(set(current_fp.keys()) - set(self.last_fp.keys()))
                    removed = len(set(self.last_fp.keys()) - set(current_fp.keys()))
                    modified = len([k for k in current_fp if k in self.last_fp and current_fp[k] != self.last_fp[k]])
                    written = [state[1] for k, state in current_fp.items() if self.last_fp.get(k) != state]

                    started = time.monotonic()
                    count = self.builder.build(settle=self.interval)
                    elapsed = time.monotonic() - started
                    self.last_fp = current_fp

                    details = []
                    if added: details.append(f"+{added} new")
                    if modified: details.append(f"{modified} updated")
                    if removed: details.append(f"-{removed} removed")
                    if self.builder.pending:
                        details.append(f"{len(self.builder.pending)} not indexed yet")
                    changes_str = ", ".join(details) if details else "retried skipped debs"
                    timing = f"in {elapsed:.2f}s"
                    if written:
                        timing += f", {time.time() - max(written):.1f}s after the newest deb was written"

                    print(
                        f"\n==> [{datetime.now().strftime('%H:%M:%S')}] [Watcher] Detected {changes_str}: "
                        f"regenerated index ({count} packages available) {timing}",
                        flush=True,
                    )
            except Exception as e:
                print(f"[Watcher Error] {e}", file=sys.stderr)


DEVICE_PIN_PATH = "/var/jb/etc/apt/preferences.d/lan-repo"


def device_pin_content(origin: str) -> str:
    """APT pin that prefers this repo over Procursus, which pins itself at 1001.

    Above 1000 apt also downgrades to this repo, so a package it has always wins.
    """
    return (
        "Package: *\n"
        f"Pin: release o={origin}\n"
        "Pin-Priority: 1005\n"
    )


def configure_device_source(device_ip: str, repo_url: str, origin: str) -> bool:
    """Install the LAN repo's source and APT pin on the jailbroken iPad."""
    source_content = (
        "Types: deb\n"
        f"URIs: {repo_url}\n"
        "Suites: ./\n"
        "Components:\n"
        "Trusted: yes\n"
    )

    print(f"==> Pairing with device at {device_ip}...")
    try:
        # Write .sources file and the pin together, so the repo is never active unpinned
        cmd_write = (
            f"cat > /var/jb/etc/apt/sources.list.d/lan-repo.sources <<'EOF'\n"
            f"{source_content}"
            "EOF\n"
            f"cat > {DEVICE_PIN_PATH} <<'EOF'\n"
            f"{device_pin_content(origin)}"
            "EOF\n"
        )
        subprocess.run(
            ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", f"root@{device_ip}", cmd_write],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        print("    Installed /var/jb/etc/apt/sources.list.d/lan-repo.sources")
        print(f"    Installed {DEVICE_PIN_PATH}")

        # Update APT cache for this repo
        print("    Running apt-get update on device...")
        res_apt = subprocess.run(
            ["ssh", "-o", "BatchMode=yes", f"root@{device_ip}",
             "apt-get update -o Dir::Etc::sourcelist=/var/jb/etc/apt/sources.list.d/lan-repo.sources"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        if res_apt.returncode == 0:
            print("    Device APT index updated successfully!")
            return True
        else:
            print(f"    Notice: apt-get update returned code {res_apt.returncode}:\n{res_apt.stderr.strip()}")
            return True
    except subprocess.CalledProcessError as e:
        print(f"Error communicating with device at {device_ip}: {e}", file=sys.stderr)
        return False


def remove_device_source(device_ip: str) -> bool:
    """Remove the LAN repo's source and APT pin from the iPad."""
    print(f"==> Removing LAN repository from device at {device_ip}...")
    try:
        subprocess.run(
            ["ssh", "-o", "BatchMode=yes", f"root@{device_ip}", f"rm -f /var/jb/etc/apt/sources.list.d/lan-repo.sources {DEVICE_PIN_PATH}"],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        print("    Removed /var/jb/etc/apt/sources.list.d/lan-repo.sources")
        print(f"    Removed {DEVICE_PIN_PATH}")
        return True
    except subprocess.CalledProcessError as e:
        print(f"Error removing source on device: {e}", file=sys.stderr)
        return False


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Local LAN APT repository server for packages built with Procursus."
    )
    parser.add_argument(
        "--procursus",
        type=Path,
        default=None,
        help="Path to Procursus repository root (auto-detected if omitted)",
    )
    parser.add_argument(
        "--dir", "-d",
        action="append",
        type=Path,
        dest="extra_dirs",
        help="Additional directories containing .deb files to index (can be specified multiple times)",
    )
    parser.add_argument(
        "--port", "-p",
        type=int,
        default=8080,
        help="Port to bind the HTTP server to (default: 8080)",
    )
    parser.add_argument(
        "--bind", "-b",
        default="0.0.0.0",
        help="Host address to bind to (default: 0.0.0.0)",
    )
    parser.add_argument(
        "--device",
        nargs="?",
        const="192.168.1.8",
        default=None,
        help="Device IP to automatically configure over SSH (default: 192.168.1.8)",
    )
    parser.add_argument(
        "--remove-device",
        nargs="?",
        const="192.168.1.8",
        default=None,
        help="Remove repository configuration from device over SSH",
    )
    parser.add_argument(
        "--repo-dir",
        type=Path,
        default=Path.home() / ".local/share/jailbreak-lan-repo",
        help="Directory to store repository metadata and symlinks (default: ~/.local/share/jailbreak-lan-repo)",
    )
    parser.add_argument(
        "--name",
        default="Local Procursus LAN Repo",
        help="Repository label name displayed in Sileo/Zebra",
    )
    parser.add_argument(
        "--no-watch",
        action="store_true",
        help="Disable auto-watching directory for newly built packages",
    )
    parser.add_argument(
        "--build-only",
        action="store_true",
        help="Build the repository metadata and exit without starting server",
    )
    parser.add_argument(
        "--status",
        action="store_true",
        help="Scan and list discovered packages and exit",
    )
    parser.add_argument(
        "--scheme",
        choices=["rootless", "rootful", "all"],
        default="rootless",
        help="Packaging scheme to serve (default: rootless; filters out roothide and arm64e packages)",
    )
    parser.add_argument(
        "-v", "--verbose",
        action="store_true",
        help="Enable verbose output",
    )

    args = parser.parse_args()

    raise_priority()

    # Handle device source removal
    if args.remove_device:
        remove_device_source(args.remove_device)
        return 0

    # Auto-detect Procursus directories
    source_dirs: List[Path] = []
    if args.procursus:
        proc_dist = args.procursus / "build_dist"
        if proc_dist.is_dir():
            source_dirs.append(proc_dist)
        else:
            source_dirs.append(args.procursus)
    else:
        # Search candidate locations
        candidates = [
            Path(os.environ.get("XIOS_PROCURSUS", "/home/pi/repos/Procursus-roothide")) / "build_dist",
            Path("/home/pi/repos/Procursus/build_dist"),
            Path.cwd().parent / "Procursus-roothide/build_dist",
            Path.cwd().parent / "Procursus/build_dist",
        ]
        for c in candidates:
            if c.is_dir():
                source_dirs.append(c)
                break

    # Also search local repo debs and tweak package output if present
    repo_debs = Path.cwd() / "repo/debs"
    if repo_debs.is_dir():
        source_dirs.append(repo_debs)

    if args.extra_dirs:
        for d in args.extra_dirs:
            if d.is_dir():
                source_dirs.append(d)

    if not source_dirs:
        print("Error: No valid package source directories found. Specify with --procursus or --dir.", file=sys.stderr)
        return 1

    builder = LanRepoBuilder(
        repo_dir=args.repo_dir,
        source_dirs=source_dirs,
        repo_name=args.name,
        scheme=args.scheme,
        verbose=args.verbose,
    )

    if args.status:
        debs = builder.scan_debs()
        print(f"Scanned source directories ({len(source_dirs)}):")
        for sd in source_dirs:
            print(f"  - {sd}")
        print(f"\nFound {len(debs)} package(s):")
        for d in debs:
            parsed = get_deb_control_fields(d)
            if parsed:
                _, fields = parsed
                pkg = fields.get("Package", "?")
                ver = fields.get("Version", "?")
                arch = fields.get("Architecture", "?")
                print(f"  * {pkg} ({ver}) [{arch}] -> {d.name}")
            else:
                print(f"  * {d.name}")
        return 0

    # The index points Sileo at depictions served from this repo, so it needs the public URL.
    lan_ip = get_lan_ip(args.device if args.device else "192.168.1.8")
    builder.depiction_base = f"http://{lan_ip}:{args.port}/"

    # Build the repository files
    print(f"==> Indexing packages from {len(source_dirs)} source directory/directories...")
    started = time.monotonic()
    package_count = builder.build()
    print(f"    Indexed {package_count} package(s) into {builder.repo_dir} in {time.monotonic() - started:.2f}s")

    if args.build_only:
        return 0

    # Start HTTP server
    server_port = args.port

    # Try binding port, with fallback to subsequent ports if busy
    server = None
    for p in range(server_port, server_port + 10):
        try:
            handler_factory = lambda *h_args, **h_kwargs: LanRepoHandler(*h_args, directory=str(builder.repo_dir), **h_kwargs)
            server = LanRepoServer((args.bind, p), handler_factory)
            server_port = p
            break
        except OSError as e:
            if p == server_port + 9:
                print(f"Error: Could not bind to port {args.port} or subsequent ports: {e}", file=sys.stderr)
                return 1

    repo_url = f"http://{lan_ip}:{server_port}/"
    if repo_url != builder.depiction_base:  # the port was busy: the index must name the real one
        builder.depiction_base = repo_url
        builder.build()

    # Start server in background thread so it can respond to requests during device pairing
    server_thread = threading.Thread(target=server.serve_forever, daemon=True)
    server_thread.start()

    # Start watcher thread if requested
    if not args.no_watch:
        watcher = LanRepoWatcher(builder)
        watcher.start()

    # Configure device if requested
    if args.device:
        configure_device_source(args.device, repo_url, builder.origin)

    # Print summary instructions
    print("\n" + "=" * 65)
    print(f"  LAN APT Repository Running at: {repo_url}")
    print("=" * 65)
    print(f"  Repository Root : {builder.repo_dir}")
    print(f"  Packages Active : {package_count}")
    print(f"  Live Auto-Watch : {'Enabled' if not args.no_watch else 'Disabled'}")
    print("-" * 65)
    print("  iPad Sileo / Zebra:")
    print(f"    Add Source URL: {repo_url}")
    print("\n  iPad Command Line (/var/jb/etc/apt/sources.list.d/lan.sources):")
    print(f"    Types: deb")
    print(f"    URIs: {repo_url}")
    print(f"    Suites: ./")
    print(f"    Components:")
    print(f"    Trusted: yes")
    print("=" * 65)
    print("  Press Ctrl+C to stop server.\n")

    # Handle SIGINT cleanly
    def handle_exit(signum, frame):
        print("\nStopping LAN repository server...")
        server.shutdown()
        server.server_close()
        sys.exit(0)

    signal.signal(signal.SIGINT, handle_exit)
    signal.signal(signal.SIGTERM, handle_exit)

    try:
        while server_thread.is_alive():
            server_thread.join(timeout=1.0)
    except KeyboardInterrupt:
        pass
    finally:
        server.shutdown()
        server.server_close()

    return 0


if __name__ == "__main__":
    sys.exit(main())
