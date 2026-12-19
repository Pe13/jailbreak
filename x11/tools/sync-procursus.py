#!/usr/bin/env python3
"""Bidirectional sync bridge between this repository and an external Procursus tree.

Usage:
    x11/tools/sync-procursus.py /path/to/Procursus [options]

Modes and Behavior:
    1. Clean copy / Initial sync:
       If the target Procursus directory has never been synced, it applies the
       common toolchain edits (procursus-common-edits.py), copies all custom
       recipes (makefiles/*.mk), package control files (build_info/*), and quilt
       port patches (build_patch/*) from this repository to Procursus, and saves
       a sync manifest (.xios-sync.json) in the Procursus root.

    2. Incremental two-way sync:
       - Changes in Procursus (e.g. modified patches or recipes) that have not been
         touched in this repo are pulled back into this repo.
       - Changes in this repo that have not been touched in Procursus are pushed
         forward into Procursus.
       - If a file has been modified on BOTH sides with different contents (e.g. you
         modified a patch in Procursus, but pulled an upstream commit in this repo
         that also changed that patch), the script REFUSES to overwrite and raises
         a conflict error listing the diverged files and commits.

Options:
    --status       Show sync status without making any changes
    --dry-run      Show planned actions without modifying any files
    --force-push   Resolve all differences by overwriting Procursus from this repo
    --force-pull   Resolve all differences by pulling Procursus changes into this repo
    --skip-edits   Skip running procursus-common-edits.py on initial sync
    -v, --verbose  Print detailed information for each checked file
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple


class SyncConflictError(Exception):
    """Raised when both repositories have diverged on the same file."""
    pass


def file_sha256(path: Path) -> str:
    """Compute the SHA256 hex digest of a file."""
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()


def get_git_head(repo_dir: Path) -> Optional[str]:
    """Return the HEAD commit hash if repo_dir is in git."""
    try:
        res = subprocess.run(
            ["git", "-C", str(repo_dir), "rev-parse", "HEAD"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=True,
        )
        return res.stdout.strip()
    except Exception:
        return None


def get_git_file_commits(repo_dir: Path, from_commit: str, file_relpath: str) -> List[str]:
    """Return commits modifying file_relpath between from_commit and HEAD."""
    try:
        res = subprocess.run(
            ["git", "-C", str(repo_dir), "log", "--oneline", f"{from_commit}..HEAD", "--", file_relpath],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=True,
        )
        return [line.strip() for line in res.stdout.splitlines() if line.strip()]
    except Exception:
        return []


class ProcursusSyncBridge:
    MANIFEST_NAME = ".xios-sync.json"

    def __init__(
        self,
        jb_root: Path,
        proc_root: Path,
        target: str = "rootless-1900",
        cfver: Optional[str] = None,
        no_pgp: bool = True,
        verbose: bool = False,
        only: Optional[List[str]] = None,
    ):
        self.jb_root = jb_root.resolve()
        self.proc_root = proc_root.resolve()
        self.verbose = verbose
        self.manifest_path = self.proc_root / self.MANIFEST_NAME
        self.target_name = target
        self.no_pgp = no_pgp
        self.only = only

        self.memo_target, self.memo_cfver = self._resolve_target(target, cfver_override=cfver)

        if not self.proc_root.is_dir():
            raise ValueError(f"Procursus directory does not exist: {self.proc_root}")

        # Validate that proc_root looks like a Procursus tree
        if not (self.proc_root / "Makefile").exists() and not (self.proc_root / "makefiles").exists():
            if not (self.proc_root / ".git").exists():
                raise ValueError(
                    f"Directory '{self.proc_root}' does not appear to be a Procursus repository "
                    "(missing Makefile, makefiles/ directory, and .git)."
                )

    def _resolve_target(self, target_name: str, cfver_override: Optional[str] = None) -> Tuple[str, str]:
        """Resolve target name to (memo_target, memo_cfver).
        Looks in x11/linux-build/targets/<target_name>.env first.
        """
        memo_target = target_name
        memo_cfver = "1900"

        env_candidates = [
            self.jb_root / f"x11/linux-build/targets/{target_name}.env",
            self.jb_root / f"x11/linux-build/targets/{target_name}",
        ]
        for env_path in env_candidates:
            if env_path.is_file():
                with open(env_path, "r", encoding="utf-8") as f:
                    for line in f:
                        line = line.strip()
                        if not line or line.startswith("#"):
                            continue
                        if line.startswith("memo_target="):
                            memo_target = line.split("=", 1)[1].strip()
                        elif line.startswith("memo_cfver="):
                            memo_cfver = line.split("=", 1)[1].strip()
                break

        if cfver_override:
            memo_cfver = cfver_override

        return memo_target, memo_cfver

    def discover_mappings(self) -> Dict[str, Path]:
        """
        Discover all files in jailbreak repo that map into Procursus.
        Returns: { procursus_rel_path: jailbreak_abs_path }
        """
        mappings: Dict[str, Path] = {}

        # 1. Recipes: x11/linux-build/recipes/*.mk
        recipes_dir = self.jb_root / "x11/linux-build/recipes"
        if recipes_dir.is_dir():
            for p in sorted(recipes_dir.glob("*.mk")):
                if p.is_file():
                    mappings[f"makefiles/{p.name}"] = p

        # (recipes-ladybird/ and build_info-ladybird/ were merged into recipes/ and
        # build_info/ on 2026-12-13.)

        # 1b. Companion fixup scripts and sources: x11/linux-build/recipes/* (non-.mk) -> build_fixes/*
        if recipes_dir.is_dir():
            for p in sorted(recipes_dir.rglob("*")):
                if p.is_file() and not p.name.endswith(".mk") and "__pycache__" not in p.parts:
                    rel = p.relative_to(recipes_dir)
                    if rel.parts[0] == "build_info":
                        continue
                    mappings[f"build_fixes/{rel.as_posix()}"] = p

        # 1c. Sources of the libEGL shim, which live with the compositor (recipes/xios-egl-shim.mk)
        for rel in (
            "x11/wayland/iosc_egl_shim.c",
            "x11/wayland/iosc-iosurface.xml",
            "x11/wayland/xios_metal_sync.m",
            "x11/wayland/xios_metal_sync.h",
            "x11/apps/shared/XiosMetalEventBroker.m",
            "x11/apps/shared/XiosMetalEventBroker.h",
            "x11/apps/shared/XiosProtocol.h",
        ):
            p = self.jb_root / rel
            if p.is_file():
                mappings[f"build_fixes/xios-egl-shim/{p.name}"] = p

        # 2. Build Info: x11/linux-build/build_info/*
        build_info_dir = self.jb_root / "x11/linux-build/build_info"
        if build_info_dir.is_dir():
            for p in sorted(build_info_dir.glob("*")):
                if p.is_file():
                    mappings[f"build_info/{p.name}"] = p
                    if p.name.endswith(".xml"):
                        mappings[f"build_misc/entitlements/{p.name}"] = p

        # Build Info in recipes/build_info/* (unique controls like xwayland, libdrm, libenet, etc.)
        recipes_bi_dir = recipes_dir / "build_info"
        if recipes_bi_dir.is_dir():
            for p in sorted(recipes_bi_dir.glob("*")):
                rel_key = f"build_info/{p.name}"
                if rel_key not in mappings and p.is_file():
                    mappings[rel_key] = p
                    # Entitlements are signed from build_misc/entitlements, as for
                    # build_info/ above (xwayland-ent.xml was only copied to build_info/).
                    if p.name.endswith(".xml"):
                        mappings.setdefault(f"build_misc/entitlements/{p.name}", p)

        # 3. Port patches: x11/ports/<pkg>/patches/* -> build_patch/<pkg>/*
        # Read series file if present and only map active patches, excluding 'series'
        ports_dir = self.jb_root / "x11/ports"
        if ports_dir.is_dir():
            for pkg_dir in sorted(ports_dir.iterdir()):
                if not pkg_dir.is_dir():
                    continue
                patch_dir = pkg_dir / "patches"
                if patch_dir.is_dir():
                    series_file = patch_dir / "series"
                    if series_file.is_file():
                        try:
                            with open(series_file, "r", encoding="utf-8") as sf:
                                for line in sf:
                                    line = line.split("#", 1)[0].strip()
                                    if not line:
                                        continue
                                    patch_name = line.split()[0]
                                    patch_file = patch_dir / patch_name
                                    if patch_file.is_file():
                                        mappings[f"build_patch/{pkg_dir.name}/{patch_name}"] = patch_file
                        except Exception:
                            pass
                    else:
                        for patch_file in sorted(patch_dir.glob("*")):
                            if patch_file.is_file() and patch_file.name != "series":
                                mappings[f"build_patch/{pkg_dir.name}/{patch_file.name}"] = patch_file

        # 4. Host build tools: x11/linux-build/tools/macho-*.py -> build_tools/
        for tool in sorted((self.jb_root / "x11/linux-build/tools").glob("macho-*.py")):
            mappings[f"build_tools/{tool.name}"] = tool

        # 5. Vendored Vala bindings: x11/linux-build/vapi/* -> build_tools/vapi/*
        vapi_dir = self.jb_root / "x11/linux-build/vapi"
        if vapi_dir.is_dir():
            for p in sorted(vapi_dir.glob("*")):
                if p.is_file() and p.name != "README.md":
                    mappings[f"build_tools/vapi/{p.name}"] = p

        if self.only:
            mappings = {k: v for k, v in mappings.items() if self.matches_only(k, self.only)}

        return mappings

    @staticmethod
    def matches_only(rel_path: str, patterns: List[str]) -> bool:
        for pat in patterns:
            pat = pat.strip()
            if not pat:
                continue
            if pat == rel_path or pat in rel_path:
                return True
            if rel_path == f"makefiles/{pat}.mk" or rel_path.startswith(f"makefiles/{pat}."):
                return True
            if rel_path.startswith(f"build_info/{pat}"):
                return True
            if rel_path.startswith(f"build_patch/{pat}/") or rel_path == f"build_patch/{pat}":
                return True
            if rel_path.startswith(f"build_fixes/{pat}"):
                return True
        return False

    def run_common_edits(self) -> bool:
        """Run procursus-common-edits.py on Procursus tree."""
        script_path = self.jb_root / "x11/linux-build/procursus-common-edits.py"
        if not script_path.is_file():
            print(f"Warning: {script_path} not found, skipping toolchain edits.", file=sys.stderr)
            return False

        print(f"==> Applying common toolchain edits to Procursus tree...")
        cmd = [
            sys.executable,
            str(script_path),
            "--target",
            self.memo_target,
            "--cfver",
            self.memo_cfver,
        ]
        if not self.no_pgp:
            cmd.append("--pgp")

        try:
            res = subprocess.run(
                cmd,
                cwd=str(self.proc_root),
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                check=True,
            )
            if self.verbose and res.stdout:
                for line in res.stdout.splitlines():
                    print(f"    {line}")
            print("    Toolchain edits applied successfully.")
            return True
        except subprocess.CalledProcessError as e:
            print(f"Error running procursus-common-edits.py:\n{e.stderr}", file=sys.stderr)
            return False

    def load_manifest(self) -> Optional[dict]:
        """Load the sync manifest from Procursus root if present."""
        if not self.manifest_path.is_file():
            return None
        try:
            with open(self.manifest_path, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception as e:
            print(f"Warning: Failed to parse {self.manifest_path}: {e}", file=sys.stderr)
            return None

    def save_manifest(
        self,
        file_hashes: Dict[str, Dict[str, str]],
        jb_commit: Optional[str],
        target: Optional[str] = None,
        cfver: Optional[str] = None,
    ) -> None:
        """Save sync manifest to Procursus root."""
        data = {
            "version": 1,
            "last_sync_utc": datetime.now(timezone.utc).isoformat(),
            "jb_head_commit": jb_commit or "",
            "target": target or self.memo_target,
            "cfver": cfver or self.memo_cfver,
            "files": file_hashes,
        }
        with open(self.manifest_path, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, sort_keys=True)
            f.write("\n")

    def sync(
        self,
        dry_run: bool = False,
        status_only: bool = False,
        force_push: bool = False,
        force_pull: bool = False,
        skip_edits: bool = False,
    ) -> int:
        """Execute bidirectional synchronization."""
        if force_push and force_pull:
            print("ERROR: Cannot specify both --force-push and --force-pull.", file=sys.stderr)
            return 2

        manifest = self.load_manifest()
        mappings = self.discover_mappings()
        current_jb_commit = get_git_head(self.jb_root)

        is_initial_sync = manifest is None

        if is_initial_sync:
            return self._handle_initial_sync(
                mappings=mappings,
                current_jb_commit=current_jb_commit,
                dry_run=dry_run,
                status_only=status_only,
                skip_edits=skip_edits,
            )
        else:
            return self._handle_incremental_sync(
                manifest=manifest,
                mappings=mappings,
                current_jb_commit=current_jb_commit,
                dry_run=dry_run,
                status_only=status_only,
                force_push=force_push,
                force_pull=force_pull,
                skip_edits=skip_edits,
            )

    def _handle_initial_sync(
        self,
        mappings: Dict[str, Path],
        current_jb_commit: Optional[str],
        dry_run: bool,
        status_only: bool,
        skip_edits: bool,
    ) -> int:
        print(f"==> Initializing sync: Fresh/unlinked Procursus tree at {self.proc_root}")
        print(f"    Discovered {len(mappings)} files to synchronize from jailbreak repo.")

        if status_only:
            print("    Status: Clean initial state. Ready to apply all package recipes and patches.")
            self.patch_makefile_defaults(status_only=True)
            return 0

        # Check for pre-existing modifications in Procursus that would be overwritten
        conflicts = []
        for proc_rel, jb_path in mappings.items():
            proc_file = self.proc_root / proc_rel
            if proc_file.exists():
                # If content differs from jailbreak repo, warn
                jb_sha = file_sha256(jb_path)
                proc_sha = file_sha256(proc_file)
                if jb_sha != proc_sha:
                    conflicts.append((proc_rel, proc_file))

        if conflicts:
            print(f"Notice: {len(conflicts)} files already exist in Procursus with differing contents.", file=sys.stderr)
            if self.verbose:
                for rel, _ in conflicts[:10]:
                    print(f"   existing: {rel}", file=sys.stderr)
            print("They will be updated with this repo's version to establish a clean base.")

        if dry_run:
            print("==> [DRY RUN] Would run common toolchain edits and copy all mapped files.")
            return 0

        if not skip_edits and not self.only:
            self.run_common_edits()

        print("==> Copying recipes, build_info, and patches into Procursus...")
        file_hashes: Dict[str, Dict[str, str]] = {}
        count = 0
        for proc_rel, jb_path in mappings.items():
            proc_file = self.proc_root / proc_rel
            proc_file.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(jb_path, proc_file)
            sha = file_sha256(proc_file)
            file_hashes[proc_rel] = {
                "jb_rel": str(jb_path.relative_to(self.jb_root)),
                "sha256": sha,
            }
            count += 1

        self.save_manifest(file_hashes, current_jb_commit, target=self.memo_target, cfver=self.memo_cfver)
        print(f"==> Initial sync complete: {count} files synchronized and manifest created at {self.manifest_path.name}.")
        return 0

    def _is_managed_patch(self, pkg: str, patch_name: str) -> bool:
        """Check if a patch in build_patch/<pkg>/<patch_name> belongs to our patch stack.
        A patch is managed if:
        1. It is listed in x11/ports/<pkg>/patches/series (in jailbreak repo), OR
        2. It exists in x11/ports/<pkg>/patches/<patch_name> (in jailbreak repo) and is not 'series'.
        'series' is a Quilt manifest and must never be placed in Procursus build_patch/.
        Foreign upstream Procursus patches not in series must never be imported.
        """
        if patch_name == "series":
            return False

        jb_series = self.jb_root / f"x11/ports/{pkg}/patches/series"
        if jb_series.is_file():
            try:
                with open(jb_series, "r", encoding="utf-8") as sf:
                    for line in sf:
                        line = line.split("#", 1)[0].strip()
                        if not line:
                            continue
                        if line.split()[0] == patch_name:
                            return True
            except Exception:
                pass
            return False

        jb_patch = self.jb_root / f"x11/ports/{pkg}/patches/{patch_name}"
        return jb_patch.is_file()

    def _handle_incremental_sync(
        self,
        manifest: dict,
        mappings: Dict[str, Path],
        current_jb_commit: Optional[str],
        dry_run: bool,
        status_only: bool,
        force_push: bool,
        force_pull: bool,
        skip_edits: bool = False,
    ) -> int:
        last_jb_commit = manifest.get("jb_head_commit", "")
        manifest_files: dict = manifest.get("files", {})

        to_pull: List[Tuple[str, Path, Path, str]] = []   # (proc_rel, proc_path, jb_path, new_sha)
        to_push: List[Tuple[str, Path, Path, str]] = []   # (proc_rel, proc_path, jb_path, new_sha)
        to_delete_proc: List[Tuple[str, Path]] = []
        to_delete_jb: List[Tuple[str, Path]] = []
        conflicts: List[Tuple[str, Path, Path, str, str, str]] = [] # (proc_rel, proc_path, jb_path, base_sha, jb_sha, proc_sha)

        # Prune any series files in Procursus build_patch/* (Quilt metadata, chokes Procursus DO_PATCH)
        for k in list(manifest_files.keys()):
            if k.startswith("build_patch/") and k.endswith("/series"):
                manifest_files.pop(k, None)
                proc_file = self.proc_root / k
                if proc_file.is_file():
                    if not dry_run and not status_only:
                        proc_file.unlink()
                    elif status_only or dry_run:
                        to_delete_proc.append((k, proc_file))

        # Also remove unmanaged/foreign patches
        unmanaged_manifest_keys = [
            k for k in list(manifest_files.keys())
            if k.startswith("build_patch/") and len(k.split("/")) == 3 and not self._is_managed_patch(k.split("/")[1], k.split("/")[2])
        ]
        # A manifest entry is a file this script pushed. If the jailbreak repo no longer has
        # it (the patch was deleted, or the port's patches dir is now empty or gone), delete
        # the Procursus copy too, or DO_PATCH keeps applying it: it applies every file in
        # build_patch/<pkg>, whatever `series` says. Only an unmodified copy is deleted; a
        # copy changed in Procursus since the push is kept and reported as a conflict. Before
        # 2026-12-06 these entries were only dropped from the manifest and the files stayed.
        orphan_conflicts: List[str] = []
        for k in unmanaged_manifest_keys:
            if self.only and not self.matches_only(k, self.only):
                continue
            rec = manifest_files.pop(k, None) or {}
            proc_file = self.proc_root / k
            if not proc_file.is_file():
                continue
            if rec.get("sha256") and file_sha256(proc_file) == rec["sha256"]:
                if (k, proc_file) not in to_delete_proc:
                    to_delete_proc.append((k, proc_file))
            else:
                orphan_conflicts.append(k)
        for k in orphan_conflicts:
            print(f"Warning: {k} is gone from the jailbreak repo but was changed in Procursus; "
                  f"left in place. Delete it by hand if it is not wanted.", file=sys.stderr)

        # Also remove any unmanaged build_patch/*/series on disk even if not in manifest
        proc_build_patch = self.proc_root / "build_patch"
        if proc_build_patch.is_dir():
            for sf in sorted(proc_build_patch.glob("*/series")):
                if sf.is_file():
                    rel_k = str(sf.relative_to(self.proc_root))
                    if not dry_run and not status_only:
                        sf.unlink()
                    elif status_only or dry_run:
                        if (rel_k, sf) not in to_delete_proc:
                            to_delete_proc.append((rel_k, sf))

            # Clean up stale/unlisted patches in build_patch/<pkg> when port defines series.
            # Files Procursus itself tracks in git are its own upstream patches, never ours:
            # they are not deleted, only reported, since a port's series decides what is applied
            # and an unlisted upstream patch would be silently skipped.
            try:
                upstream_tracked = set(subprocess.run(
                    ["git", "-C", str(self.proc_root), "ls-files", "build_patch"],
                    capture_output=True, text=True, check=True).stdout.splitlines())
            except (OSError, subprocess.CalledProcessError):
                upstream_tracked = None  # unknown: delete nothing in this pass
            for pkg_dir in sorted(proc_build_patch.iterdir()):
                if not pkg_dir.is_dir():
                    continue
                if self.only and not self.matches_only(f"build_patch/{pkg_dir.name}", self.only):
                    continue
                jb_series = self.jb_root / f"x11/ports/{pkg_dir.name}/patches/series"
                if jb_series.is_file():
                    active_patches = set()
                    try:
                        with open(jb_series, "r", encoding="utf-8") as f:
                            for line in f:
                                line = line.split("#", 1)[0].strip()
                                if line:
                                    active_patches.add(line.split()[0])
                    except Exception:
                        pass
                    for p in sorted(pkg_dir.glob("*")):
                        if p.is_file() and p.name not in active_patches and p.name != "series":
                            rel_k = str(p.relative_to(self.proc_root))
                            if upstream_tracked is None or rel_k in upstream_tracked:
                                print(f"Warning: {rel_k} is a Procursus patch not listed in "
                                      f"x11/ports/{pkg_dir.name}/patches/series, so it will not be "
                                      f"applied. Add it to the series, or remove it on purpose.",
                                      file=sys.stderr)
                                continue
                            if not dry_run and not status_only:
                                p.unlink()
                                print(f"    Cleaned stale patch: {rel_k}")
                            elif status_only or dry_run:
                                if (rel_k, p) not in to_delete_proc:
                                    to_delete_proc.append((rel_k, p))

        # 1. Inspect all files currently in manifest or discovered in repo
        all_proc_keys = {k for k in (set(manifest_files.keys()) | set(mappings.keys())) if not k.endswith("/series")}

        # Also detect newly added patches in Procursus build_patch/ that are listed in series
        if proc_build_patch.is_dir():
            for pkg_dir in proc_build_patch.iterdir():
                if not pkg_dir.is_dir():
                    continue
                jb_port_dir = self.jb_root / f"x11/ports/{pkg_dir.name}/patches"
                if not jb_port_dir.is_dir():
                    continue
                series_file = jb_port_dir / "series"
                if series_file.is_file():
                    try:
                        with open(series_file, "r", encoding="utf-8") as f:
                            for line in f:
                                line = line.split("#", 1)[0].strip()
                                if not line:
                                    continue
                                patch_name = line.split()[0]
                                if patch_name != "series" and (pkg_dir / patch_name).is_file():
                                    all_proc_keys.add(f"build_patch/{pkg_dir.name}/{patch_name}")
                    except Exception:
                        pass

        for proc_rel in sorted(all_proc_keys):
            if self.only and not self.matches_only(proc_rel, self.only):
                continue
            proc_path = self.proc_root / proc_rel

            # Resolve jailbreak path
            if proc_rel in mappings:
                jb_path = mappings[proc_rel]
            elif proc_rel.startswith("build_fixes/"):
                name = proc_rel.split("/", 1)[1]
                jb_path = self.jb_root / f"x11/linux-build/recipes/{name}"
            elif proc_rel.startswith("build_patch/"):
                parts = proc_rel.split("/", 2)
                if len(parts) == 3:
                    pkg, name = parts[1], parts[2]
                    jb_path = self.jb_root / f"x11/ports/{pkg}/patches/{name}"
                else:
                    continue
            elif proc_rel.startswith("makefiles/"):
                name = proc_rel.split("/", 1)[1]
                jb_path = self.jb_root / f"x11/linux-build/recipes/{name}"
            elif proc_rel.startswith("build_info/"):
                name = proc_rel.split("/", 1)[1]
                candidates = [
                    self.jb_root / f"x11/linux-build/build_info/{name}",
                    self.jb_root / f"x11/linux-build/recipes/build_info/{name}",
                ]
                jb_path = next((c for c in candidates if c.is_file()), candidates[0])
            else:
                continue

            file_record = manifest_files.get(proc_rel)
            base_sha = file_record.get("sha256") if file_record else None

            jb_exists = jb_path.is_file()
            proc_exists = proc_path.is_file()

            jb_sha = file_sha256(jb_path) if jb_exists else None
            proc_sha = file_sha256(proc_path) if proc_exists else None

            # New file added in jailbreak
            if base_sha is None and jb_exists and not proc_exists:
                to_push.append((proc_rel, proc_path, jb_path, jb_sha))
                continue

            # New file added in Procursus
            if base_sha is None and proc_exists and not jb_exists:
                to_pull.append((proc_rel, proc_path, jb_path, proc_sha))
                continue

            # Untracked existing in both
            if base_sha is None and jb_exists and proc_exists:
                if jb_sha == proc_sha:
                    # In sync, add to manifest
                    manifest_files[proc_rel] = {
                        "jb_rel": str(jb_path.relative_to(self.jb_root)),
                        "sha256": jb_sha,
                    }
                else:
                    if force_push:
                        to_push.append((proc_rel, proc_path, jb_path, jb_sha))
                    elif force_pull:
                        to_pull.append((proc_rel, proc_path, jb_path, proc_sha))
                    else:
                        conflicts.append((proc_rel, proc_path, jb_path, "none", jb_sha, proc_sha))
                continue

            # File was tracked:
            jb_changed = (jb_sha != base_sha)
            proc_changed = (proc_sha != base_sha)

            if not jb_changed and not proc_changed:
                continue

            if force_push:
                if jb_exists:
                    to_push.append((proc_rel, proc_path, jb_path, jb_sha))
                else:
                    to_delete_proc.append((proc_rel, proc_path))
                continue

            if force_pull:
                if proc_exists:
                    to_pull.append((proc_rel, proc_path, jb_path, proc_sha))
                else:
                    to_delete_jb.append((proc_rel, jb_path))
                continue

            # Handle deletion cases
            if not jb_exists and not proc_exists:
                manifest_files.pop(proc_rel, None)
                continue

            if not jb_exists and proc_exists:
                if not proc_changed:
                    # Deleted in jailbreak, untouched in Procursus -> delete in Procursus
                    to_delete_proc.append((proc_rel, proc_path))
                else:
                    # Deleted in jailbreak, but modified in Procursus -> conflict!
                    conflicts.append((proc_rel, proc_path, jb_path, base_sha, "DELETED", proc_sha))
                continue

            if jb_exists and not proc_exists:
                if not jb_changed:
                    # Deleted in Procursus, untouched in jailbreak -> delete in jailbreak
                    to_delete_jb.append((proc_rel, jb_path))
                else:
                    # Deleted in Procursus, but modified in jailbreak -> conflict!
                    conflicts.append((proc_rel, proc_path, jb_path, base_sha, jb_sha, "DELETED"))
                continue

            # Both exist:
            if proc_changed and not jb_changed:
                # Modified only in Procursus -> Pull to jailbreak
                to_pull.append((proc_rel, proc_path, jb_path, proc_sha))
            elif jb_changed and not proc_changed:
                # Modified only in jailbreak -> Push to Procursus
                to_push.append((proc_rel, proc_path, jb_path, jb_sha))
            else:
                # Both changed
                if jb_sha == proc_sha:
                    # Both identical
                    manifest_files[proc_rel]["sha256"] = jb_sha
                else:
                    conflicts.append((proc_rel, proc_path, jb_path, base_sha, jb_sha, proc_sha))

        # Check for conflicts
        if conflicts:
            print("\n" + "=" * 70, file=sys.stderr)
            print("ERROR: Repositories are out of sync with conflicting changes!", file=sys.stderr)
            print("=" * 70, file=sys.stderr)
            print(
                f"The following {len(conflicts)} file(s) have been modified in Procursus, but also\n"
                f"changed in the jailbreak repo since the last sync baseline:\n",
                file=sys.stderr,
            )

            for proc_rel, proc_path, jb_path, base_sha, jb_sha, proc_sha in conflicts:
                print(f"  * {proc_rel}:", file=sys.stderr)
                print(f"      Procursus: {proc_sha[:10] if proc_sha != 'DELETED' else 'DELETED'}", file=sys.stderr)
                print(f"      Jailbreak: {jb_sha[:10] if jb_sha != 'DELETED' else 'DELETED'}", file=sys.stderr)
                print(f"      Base:      {base_sha[:10] if base_sha else 'NONE'}", file=sys.stderr)

                if last_jb_commit and current_jb_commit and last_jb_commit != current_jb_commit and jb_path.exists():
                    try:
                        jb_rel = str(jb_path.relative_to(self.jb_root))
                        commits = get_git_file_commits(self.jb_root, last_jb_commit, jb_rel)
                        if commits:
                            print(f"      Commits modifying {jb_rel} since last sync:", file=sys.stderr)
                            for c in commits[:3]:
                                print(f"        {c}", file=sys.stderr)
                    except Exception:
                        pass
                print("", file=sys.stderr)

            print("No files were modified. To resolve:", file=sys.stderr)
            print("  - Manually merge or reconcile the conflicting files listed above, OR", file=sys.stderr)
            print("  - Run with --force-push to overwrite Procursus with jailbreak repo versions, OR", file=sys.stderr)
            print("  - Run with --force-pull to overwrite jailbreak repo with Procursus versions.\n", file=sys.stderr)
            return 1

        # Print status summary
        print(f"==> Sync Status (baseline commit: {last_jb_commit[:10] if last_jb_commit else 'unknown'}):")
        print(f"    To pull  from Procursus -> jailbreak : {len(to_pull)} file(s)")
        print(f"    To push  from jailbreak -> Procursus : {len(to_push)} file(s)")
        print(f"    To delete in Procursus              : {len(to_delete_proc)} file(s)")
        print(f"    To delete in jailbreak              : {len(to_delete_jb)} file(s)")

        if self.verbose:
            for rel, _, _, _ in to_pull:
                print(f"    [PULL] {rel}")
            for rel, _, _, _ in to_push:
                print(f"    [PUSH] {rel}")
            for rel, _ in to_delete_proc:
                print(f"    [DELETE-PROC] {rel}")
            for rel, _ in to_delete_jb:
                print(f"    [DELETE-JB] {rel}")

        if status_only:
            if not to_pull and not to_push and not to_delete_proc and not to_delete_jb:
                print("    Everything is up to date!")
            return 0

        if dry_run:
            print("==> [DRY RUN] No files were changed.")
            return 0

        if not to_pull and not to_push and not to_delete_proc and not to_delete_jb:
            if not skip_edits and not self.only:
                self.run_common_edits()
            # Just update HEAD commit / target if changed
            if current_jb_commit and current_jb_commit != last_jb_commit:
                manifest["jb_head_commit"] = current_jb_commit
                self.save_manifest(manifest["files"], current_jb_commit, target=self.memo_target, cfver=self.memo_cfver)
            print("==> Repositories are already fully in sync. Nothing to do.")
            return 0

        # Execute actions
        print("==> Applying synchronization...")

        for proc_rel, proc_path, jb_path, new_sha in to_pull:
            jb_path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(proc_path, jb_path)
            manifest_files[proc_rel] = {
                "jb_rel": str(jb_path.relative_to(self.jb_root)),
                "sha256": new_sha,
            }
            if self.verbose:
                print(f"    Pulled:  {proc_rel} -> {jb_path.relative_to(self.jb_root)}")

        for proc_rel, proc_path, jb_path, new_sha in to_push:
            proc_path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(jb_path, proc_path)
            manifest_files[proc_rel] = {
                "jb_rel": str(jb_path.relative_to(self.jb_root)),
                "sha256": new_sha,
            }
            if self.verbose:
                print(f"    Pushed:  {jb_path.relative_to(self.jb_root)} -> {proc_rel}")

        for proc_rel, proc_path in to_delete_proc:
            if proc_path.exists():
                proc_path.unlink()
            manifest_files.pop(proc_rel, None)
            # Drop a build_patch/<pkg> dir left empty, so it looks like a port with no patches.
            if proc_rel.startswith("build_patch/") and proc_path.parent != self.proc_root / "build_patch":
                try:
                    proc_path.parent.rmdir()
                except OSError:
                    pass
            if self.verbose:
                print(f"    Deleted in Procursus: {proc_rel}")

        for proc_rel, jb_path in to_delete_jb:
            if jb_path.exists():
                jb_path.unlink()
            manifest_files.pop(proc_rel, None)
            if self.verbose:
                print(f"    Deleted in jailbreak: {jb_path.relative_to(self.jb_root)}")

        if not skip_edits and not self.only:
            self.run_common_edits()

        self.save_manifest(manifest_files, current_jb_commit, target=self.memo_target, cfver=self.memo_cfver)
        print("==> Synchronization successfully completed.")
        return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Two-way synchronization between this repository and an external Procursus checkout."
    )
    parser.add_argument(
        "procursus_path",
        type=Path,
        help="Path to the local Procursus repository checkout",
    )
    parser.add_argument(
        "--target",
        default="rootless-1900",
        help="Build target profile (from x11/linux-build/targets/<id>.env, e.g. 'rootless-1900', 'rootful-1900') or direct Procursus MEMO_TARGET name (default: rootless-1900)",
    )
    parser.add_argument(
        "--cfver",
        default=None,
        help="Override CoreFoundation version (e.g. 1900 for iOS 16). Defaults to target profile setting.",
    )
    parser.add_argument(
        "--no-pgp",
        dest="no_pgp",
        action="store_true",
        default=True,
        help="Default NO_PGP=1 in Procursus Makefile (default: enabled)",
    )
    parser.add_argument(
        "--pgp",
        dest="no_pgp",
        action="store_false",
        help="Do not default NO_PGP=1 in Procursus Makefile",
    )
    parser.add_argument(
        "--status",
        action="store_true",
        help="Check and display sync status without modifying any files",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show what actions would be performed without modifying files",
    )
    parser.add_argument(
        "--force-push",
        action="store_true",
        help="Force overwrite Procursus with this repository's version (resolves all conflicts)",
    )
    parser.add_argument(
        "--force-pull",
        action="store_true",
        help="Force overwrite this repository with Procursus's version (resolves all conflicts)",
    )
    parser.add_argument(
        "--skip-edits",
        action="store_true",
        help="Skip running procursus-common-edits.py on initial sync",
    )
    parser.add_argument(
        "-v", "--verbose",
        action="store_true",
        help="Print detailed file-by-file progress",
    )

    parser.add_argument(
        "--only",
        type=str,
        default=None,
        help="Only synchronize files matching specified package name(s) or pattern(s) (comma-separated)",
    )
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=None,
        help="Path to the jailbreak repository root (defaults to parent of this script)",
    )

    args = parser.parse_args()

    # Determine jailbreak repo root
    if args.repo_root:
        repo_root = args.repo_root.resolve()
    else:
        script_dir = Path(__file__).resolve().parent
        repo_root = script_dir.parent.parent  # x11/tools/ -> jailbreak root
        if not (repo_root / "x11").is_dir() or not (repo_root / "AGENTS.md").is_file():
            repo_root = Path.cwd().resolve()

    only_patterns = [p.strip() for p in args.only.split(",")] if args.only else None

    try:
        bridge = ProcursusSyncBridge(
            jb_root=repo_root,
            proc_root=args.procursus_path,
            target=args.target,
            cfver=args.cfver,
            no_pgp=args.no_pgp,
            verbose=args.verbose,
            only=only_patterns,
        )
        return bridge.sync(
            dry_run=args.dry_run,
            status_only=args.status,
            force_push=args.force_push,
            force_pull=args.force_pull,
            skip_edits=args.skip_edits,
        )
    except SyncConflictError as e:
        print(f"SYNC CONFLICT ERROR: {e}", file=sys.stderr)
        return 1
    except ValueError as e:
        print(f"CONFIGURATION ERROR: {e}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("\nInterrupted.", file=sys.stderr)
        return 130


if __name__ == "__main__":
    sys.exit(main())
