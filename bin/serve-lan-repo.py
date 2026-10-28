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
import email.utils
import gzip
import hashlib
import http.server
import os
import pathlib
import re
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple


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


def file_checksums(path: Path) -> Tuple[int, str, str, str]:
    """Return (size, md5, sha1, sha256) of a file."""
    md5 = hashlib.md5()
    sha1 = hashlib.sha1()
    sha256 = hashlib.sha256()
    size = 0

    with open(path, "rb") as f:
        while chunk := f.read(65536):
            size += len(chunk)
            md5.update(chunk)
            sha1.update(chunk)
            sha256.update(chunk)

    return size, md5.hexdigest(), sha1.hexdigest(), sha256.hexdigest()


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
        self.packages_file = self.repo_dir / "Packages"
        self.packages_gz_file = self.repo_dir / "Packages.gz"
        self.release_file = self.repo_dir / "Release"
        self.icon_file = self.repo_dir / "CydiaIcon.png"
        self._lock = threading.Lock()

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

    def build(self) -> int:
        """Regenerate repository files (Packages, Packages.gz, Release, debs symlinks).
        Returns the number of indexed packages.
        """
        with self._lock:
            self.repo_dir.mkdir(parents=True, exist_ok=True)
            self.debs_dir.mkdir(parents=True, exist_ok=True)

            discovered_debs = self.scan_debs()

            # Clean up stale symlinks in debs/
            current_deb_names = {p.name for p in discovered_debs}
            for existing in self.debs_dir.iterdir():
                if existing.is_symlink() or existing.is_file():
                    if existing.name not in current_deb_names:
                        try:
                            existing.unlink()
                        except OSError:
                            pass

            package_stanzas: List[str] = []
            if self.scheme == "rootless":
                architectures: Set[str] = {"iphoneos-arm64", "all"}
            elif self.scheme == "rootful":
                architectures: Set[str] = {"iphoneos-arm", "all"}
            else:
                architectures: Set[str] = {"iphoneos-arm64", "iphoneos-arm", "all"}

            for deb_path in discovered_debs:
                parsed = get_deb_control_fields(deb_path)
                if not parsed:
                    if self.verbose:
                        print(f"Warning: Failed to parse control from {deb_path}", file=sys.stderr)
                    continue

                raw_ctrl, fields = parsed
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
                symlink_target = self.debs_dir / deb_path.name
                if symlink_target.is_symlink() or symlink_target.is_file():
                    try:
                        symlink_target.unlink()
                    except OSError:
                        pass
                try:
                    symlink_target.symlink_to(deb_path)
                except OSError:
                    # Fallback to copy if filesystem does not support symlinks
                    shutil.copy2(deb_path, symlink_target)

                # Calculate checksums
                size, md5, sha1, sha256 = file_checksums(deb_path)

                # Stanza in flat repository points to debs/<filename>
                stanza_lines = [raw_ctrl]
                stanza_lines.append(f"Filename: debs/{deb_path.name}")
                stanza_lines.append(f"Size: {size}")
                stanza_lines.append(f"MD5sum: {md5}")
                stanza_lines.append(f"SHA1: {sha1}")
                stanza_lines.append(f"SHA256: {sha256}")

                package_stanzas.append("\n".join(stanza_lines))

            # 1. Write Packages
            packages_content = ("\n\n".join(package_stanzas) + "\n").encode("utf-8")
            self.packages_file.write_bytes(packages_content)

            # 2. Write Packages.gz
            packages_gz_content = gzip.compress(packages_content, mtime=0)
            self.packages_gz_file.write_bytes(packages_gz_content)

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
            self.release_file.write_bytes(("\n".join(release_lines) + "\n").encode("utf-8"))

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
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-cache, no-store, must-revalidate")
        super().end_headers()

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


class LanRepoWatcher(threading.Thread):
    """Background watcher that detects new or modified .deb files and rebuilds the repo index."""

    def __init__(self, builder: LanRepoBuilder, interval: float = 2.0):
        super().__init__(daemon=True)
        self.builder = builder
        self.interval = interval
        self.last_fp = builder.get_fingerprint()
        self.running = True

    def run(self):
        while self.running:
            time.sleep(self.interval)
            try:
                current_fp = self.builder.get_fingerprint()
                if current_fp != self.last_fp:
                    added = len(set(current_fp.keys()) - set(self.last_fp.keys()))
                    removed = len(set(self.last_fp.keys()) - set(current_fp.keys()))
                    modified = len([k for k in current_fp if k in self.last_fp and current_fp[k] != self.last_fp[k]])

                    count = self.builder.build()
                    self.last_fp = current_fp

                    details = []
                    if added: details.append(f"+{added} new")
                    if modified: details.append(f"{modified} updated")
                    if removed: details.append(f"-{removed} removed")
                    changes_str = ", ".join(details) if details else "files changed"

                    print(f"\n==> [Watcher] Detected {changes_str}: regenerated index ({count} packages available)")
            except Exception as e:
                print(f"[Watcher Error] {e}", file=sys.stderr)


def configure_device_source(device_ip: str, repo_url: str) -> bool:
    """Configure /var/jb/etc/apt/sources.list.d/lan-repo.sources on the jailbroken iPad."""
    source_content = (
        "Types: deb\n"
        f"URIs: {repo_url}\n"
        "Suites: ./\n"
        "Components:\n"
        "Trusted: yes\n"
    )

    print(f"==> Pairing with device at {device_ip}...")
    try:
        # Write .sources file
        cmd_write = (
            f"cat > /var/jb/etc/apt/sources.list.d/lan-repo.sources <<'EOF'\n"
            f"{source_content}"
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
    """Remove /var/jb/etc/apt/sources.list.d/lan-repo.sources from the iPad."""
    print(f"==> Removing LAN repository from device at {device_ip}...")
    try:
        subprocess.run(
            ["ssh", "-o", "BatchMode=yes", f"root@{device_ip}", "rm -f /var/jb/etc/apt/sources.list.d/lan-repo.sources"],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        print("    Removed /var/jb/etc/apt/sources.list.d/lan-repo.sources")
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
            Path("/home/pi/repos/Procursus-roothide/build_dist"),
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

    # Build the repository files
    print(f"==> Indexing packages from {len(source_dirs)} source directory/directories...")
    package_count = builder.build()
    print(f"    Indexed {package_count} package(s) into {builder.repo_dir}")

    if args.build_only:
        return 0

    # Start HTTP server
    lan_ip = get_lan_ip(args.device if args.device else "192.168.1.8")
    server_port = args.port

    # Try binding port, with fallback to subsequent ports if busy
    server = None
    for p in range(server_port, server_port + 10):
        try:
            handler_factory = lambda *h_args, **h_kwargs: LanRepoHandler(*h_args, directory=str(builder.repo_dir), **h_kwargs)
            server = http.server.ThreadingHTTPServer((args.bind, p), handler_factory)
            server_port = p
            break
        except OSError as e:
            if p == server_port + 9:
                print(f"Error: Could not bind to port {args.port} or subsequent ports: {e}", file=sys.stderr)
                return 1

    repo_url = f"http://{lan_ip}:{server_port}/"

    # Start server in background thread so it can respond to requests during device pairing
    server_thread = threading.Thread(target=server.serve_forever, daemon=True)
    server_thread.start()

    # Start watcher thread if requested
    if not args.no_watch:
        watcher = LanRepoWatcher(builder)
        watcher.start()

    # Configure device if requested
    if args.device:
        configure_device_source(args.device, repo_url)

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
