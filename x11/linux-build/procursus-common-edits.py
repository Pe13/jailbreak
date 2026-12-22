#!/usr/bin/env python3
"""Toolchain fixes a fresh Procursus clone needs before anything will build here.

These are not about any one package -- they are what makes the cctools-port
cross toolchain and the staged macOS SDK work at all, so every target needs them
before `make setup`. Extracted from build.sh so a cold volume can be bootstrapped
without dragging the X server along with it (the Wayland path does not want
Xvfb).

Run from inside the Procursus checkout, in the container:

    python3 /work/procursus-common-edits.py

Idempotent. Package-specific edits (tigervnc, the Xios DDX, mesa's swrast
tweaks) stay in build.sh, which calls this first.
"""
from __future__ import annotations

import argparse
import os
import pathlib
import re
import shutil
import struct
import subprocess
import sys


def edit(path, fn):
    p = pathlib.Path(path)
    if not p.exists():
        print(f"   (absent, skipped) {path}")
        return
    s = p.read_text(encoding="utf-8")
    n = fn(s)
    if n != s:
        p.write_text(n, encoding="utf-8")
        print(f"   patched {path}")
    else:
        print(f"   (already patched) {path}")


def patch_toolchain_stamp(s):
    """Record the host tool versions a package was compiled with (owner, 2026-12-17).

    AFTER_BUILD writes them into .build_complete (it was an empty file; only its presence
    matters to the recipes), so a repackage keeps the record of the compile. PACK copies them
    into the deb's control file. Recipes that don't use these macros call BUILD_DONE and
    TOOLCHAIN_FIELD themselves. No record, no field: neither ever fails a build.
    """
    if "BUILD_DONE =" in s:
        return s
    macros = (
        "# BUILD_DONE,<work dir>: mark it built, with the host tool versions (x11/tools/toolchain-stamp.sh)\n"
        "BUILD_DONE = { bash $(XIOS_X11_DIR)/tools/toolchain-stamp.sh 2>/dev/null || true; } > $(1)/.build_complete\n"
        "# TOOLCHAIN_FIELD,<work dir>,<control file>: that record as a field of the deb\n"
        "TOOLCHAIN_FIELD = stamp=$$(head -n1 $(1)/.build_complete 2>/dev/null); "
        "[ -z \"$$stamp\" ] || echo \"Xios-Toolchain: $$stamp\" >> $(2)\n\n"
    )
    done = "\ttouch $(BUILD_WORK)/$$pkg/.build_complete; \\\n"
    size = "\techo \"Installed-Size: $$SIZE\" >> $(BUILD_DIST)/$(1)/DEBIAN/control; \\\n"
    if s.count("\nAFTER_BUILD = \\\n") != 1 or s.count(done) != 1 or s.count(size) != 1:
        raise SystemExit("procursus-common-edits: AFTER_BUILD or PACK changed; toolchain record not added")
    s = s.replace("\nAFTER_BUILD = \\\n", "\n" + macros + "AFTER_BUILD = \\\n")
    s = s.replace(done, "\t$(call BUILD_DONE,$(BUILD_WORK)/$$pkg); \\\n")
    field = (
        "\t$(call TOOLCHAIN_FIELD,$(BUILD_WORK)/$$(echo $@ | sed 's/-package//'),"
        "$(BUILD_DIST)/$(1)/DEBIAN/control); \\\n"
    )
    return s.replace(size, size + field)


def apply_all(
    memo_target: str = "iphoneos-arm64-rootless",
    memo_cfver: str = "1900",
    no_pgp: bool = True,
):
    # Default target in Makefile so `make <pkg>` builds for the desired target without CLI flags
    def patch_target_defaults(s):
        if memo_target:
            s = re.sub(
                r"^[ \t]*MEMO_TARGET[ \t]*\?=.*$",
                f"MEMO_TARGET          ?= {memo_target}",
                s,
                flags=re.MULTILINE,
            )
        if memo_cfver:
            s = re.sub(
                r"^[ \t]*MEMO_CFVER[ \t]*\?=.*$",
                f"MEMO_CFVER           ?= {memo_cfver}",
                s,
                flags=re.MULTILINE,
            )
        if no_pgp:
            if re.search(r"^[ \t]*NO_PGP[ \t]*\?=", s, flags=re.MULTILINE):
                s = re.sub(
                    r"^[ \t]*NO_PGP[ \t]*\?=.*$",
                    "NO_PGP               ?= 1",
                    s,
                    flags=re.MULTILINE,
                )
            else:
                s = re.sub(
                    r"(^[ \t]*MEMO_CFVER[ \t]*\?=.*$)",
                    r"\1\nNO_PGP               ?= 1",
                    s,
                    flags=re.MULTILINE,
                )
        return s
    edit("Makefile", patch_target_defaults)

    # Define BUILD_FIXES and XIOS_X11_DIR for companion fixup scripts
    def patch_build_fixes(s):
        if "BUILD_FIXES" not in s:
            if "BUILD_TOOLS    ?= $(REPO_BASE)/build_tools" in s:
                s = s.replace(
                    "BUILD_TOOLS    ?= $(REPO_BASE)/build_tools",
                    "BUILD_TOOLS    ?= $(REPO_BASE)/build_tools\n"
                    "BUILD_FIXES    ?= $(REPO_BASE)/build_fixes\n"
                    "XIOS_X11_DIR   ?= $(shell test -d /work/x11 && echo /work/x11 || (cd $(BUILD_ROOT)/../jailbreak/x11 2>/dev/null && pwd))",
                    1,
                )
            elif "BUILD_TOOLS" in s:
                s = re.sub(
                    r"(^[ \t]*BUILD_TOOLS[ \t]*\?=.*$)",
                    r"\1\nBUILD_FIXES    ?= $(REPO_BASE)/build_fixes\nXIOS_X11_DIR   ?= $(shell test -d /work/x11 && echo /work/x11 || (cd $(BUILD_ROOT)/../jailbreak/x11 2>/dev/null && pwd))",
                    s,
                    flags=re.MULTILINE,
                )
        if "export BUILD_ROOT" in s and "BUILD_FIXES" not in s.split("export BUILD_ROOT", 1)[1].split("\n", 1)[0]:
            s = re.sub(
                r"(export BUILD_ROOT .*BUILD_TOOLS)",
                r"\1 BUILD_FIXES XIOS_X11_DIR",
                s,
            )
        return s
    edit("Makefile", patch_build_fixes)

    # Our iOS sources get the jailbreak root at build time, from apps/shared/root-path/xios-root-path.h.
    # -idirafter: nothing in that directory may ever shadow a real dependency's header.
    def patch_root_path(s):
        if "XIOS_ROOT_CFLAGS" in s:
            return s
        return re.sub(
            r"(^XIOS_X11_DIR[ \t]*\?=.*$)",
            lambda m: m.group(1) + "\n"
            "XIOS_ROOT_CFLAGS ?= -idirafter $(XIOS_X11_DIR)/apps/shared/root-path -DXIOS_PREFIX=$(MEMO_PREFIX)\n"
            "export XIOS_ROOT_CFLAGS",
            s, count=1, flags=re.MULTILINE,
        )
    edit("Makefile", patch_root_path)

    # A package ships its changelog when build_info/<pkg>.changelog exists: PACK installs it as
    # share/doc/<pkg>/changelog.Debian.gz (the place `apt changelog` and dpkg tools look). It has to
    # happen inside PACK, right after the share/{info,doc} wipe, or that wipe would delete it.
    # A top entry that does not match the deb's version fails the package: the entry for this
    # version was not written (guide section 10). A missing file only warns (most packages have
    # none yet); -dev, -dbg and -doc debs never get one, so they stay quiet.
    changelog_block = (
        "\tif [ -f \"$(BUILD_INFO)/$(1).changelog\" ]; then \\\n"
        "\t\tmkdir -p $(BUILD_DIST)/$(1)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/doc/$(1); \\\n"
        "\t\tgzip -9n -c $(BUILD_INFO)/$(1).changelog > $(BUILD_DIST)/$(1)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/doc/$(1)/changelog.Debian.gz; \\\n"
        "\t\ttop=$$(sed -n '1s/^[^(]*(\\([^)]*\\)).*/\\1/p' $(BUILD_INFO)/$(1).changelog); \\\n"
        "\t\t[ \"$$top\" = \"$($(2))\" ] || { echo \"ERROR: $(1).changelog starts at $$top but the deb is $($(2)): add its entry (guide section 10)\"; exit 1; }; \\\n"
        "\telse \\\n"
        "\t\tcase \"$(1)\" in *-dev|*-dbg|*-doc) ;; *) echo \"WARNING: no build_info/$(1).changelog for $(1) $($(2)) (guide section 10)\";; esac; \\\n"
        "\tfi; \\\n"
    )

    def patch_changelog(s):
        if "add its entry (guide section 10)" in s:
            return s
        start = s.find("\tif [ -f \"$(BUILD_INFO)/$(1).changelog\" ]; then \\\n")
        if start >= 0:  # the older, warning-only block
            end = s.index("\tfi; \\\n", start) + len("\tfi; \\\n")
            return s[:start] + changelog_block + s[end:]
        wipe = "\trm -rf $(BUILD_DIST)/$(1)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/{info,doc}; \\\n"
        return s.replace(wipe, wipe + changelog_block, 1) if wipe in s else s
    edit("Makefile", patch_changelog)

    # A shipped Mach-O must not carry an LC_RPATH that only exists on the build host
    # (build_base, build_work) or a relative one: on the iPad each is a dead directory that
    # dyld tries for every @rpath library (gdbus: 18 failed probes per start), and it leaks
    # the host's layout. Meson's own macOS rpath cleanup never runs here, because it looks for
    # an unprefixed install_name_tool (x11/docs/handoff/port-review/RPATH.md). PACK only
    # warns for now: ~95 meson packages still carry such rpaths until the fix there is chosen.
    rpath_check = (
        "\tfind $(BUILD_DIST)/$(1) -type f -print0 | xargs -0r file -i | grep 'x-mach-binary' | sed 's/: .*//' | while read -r file; do \\\n"
        "\t\t$(OTOOL) -l \"$$file\" | awk '/cmd LC_RPATH/{r=1} r&&/^ *path /{print $$2; r=0}' | while read -r rp; do \\\n"
        "\t\t\tcase \"$$rp\" in @*|$(MEMO_PREFIX)/*|/usr/lib/*|/System/*) ;; \\\n"
        "\t\t\t*) echo \"WARNING: $(1): $${file\\#$(BUILD_DIST)/$(1)} has LC_RPATH $$rp, a path that is not on the device (port-review/RPATH.md)\";; esac; \\\n"
        "\t\tdone; \\\n"
        "\tdone; \\\n"
    )

    def patch_rpath_check(s):
        if "a path that is not on the device (port-review/RPATH.md)" in s:
            return s
        anchor = "\tSIZE=$$(du -sk $(BUILD_DIST)/$(1) | cut -f 1); \\\n"
        if s.count(anchor) != 1:
            raise SystemExit("procursus-common-edits: PACK's SIZE line not found once; rpath check not added")
        return s.replace(anchor, rpath_check + anchor, 1)
    edit("Makefile", patch_rpath_check)
    edit("Makefile", patch_toolchain_stamp)

    # DO_PATCH was a loop whose status is the last patch's, so a patch that failed in the
    # middle was skipped silently. Stop at the first one, in patch's non-interactive mode
    # (-f), and fail if a patch file cannot be read. No directory or an empty one is fine
    # (upstream's `cd` failure made the loop run over the repository root instead).
    # Braces, not a subshell: some recipes call it inside an `if ...; \` line.
    def patch_do_patch(s):
        if "did not apply to" in s:
            return s
        new = (
            "DO_PATCH    = { if [ -d $(BUILD_PATCH)/$(1) ]; then set -o pipefail; cd $(BUILD_PATCH)/$(1); \\\n"
            "\tfor PATCHFILE in *; do \\\n"
            "\t\t[ -f \"$$PATCHFILE\" ] || continue; \\\n"
            "\t\tif [ ! -f $(BUILD_WORK)/$(2)/$$PATCHFILE.done ]; then \\\n"
            "\t\t\tsed -e 's|@MEMO_PREFIX@|$(MEMO_PREFIX)|g' -e 's|@MEMO_SUB_PREFIX@|$(MEMO_SUB_PREFIX)|g' -e 's|@MEMO_ALT_PREFIX@|$(MEMO_ALT_PREFIX)|g' \"$$PATCHFILE\" | patch -sNf -d $(BUILD_WORK)/$(2) $(3) && \\\n"
            "\t\t\ttouch $(BUILD_WORK)/$(2)/$$PATCHFILE.done || \\\n"
            "\t\t\t{ echo \"ERROR: $$PATCHFILE did not apply to $(2); the tree is now half patched, use rebuild-<pkg> after fixing it\" >&2; exit 1; }; \\\n"
            "\t\tfi; \\\n"
            "\tdone; set +o pipefail; fi; }\n"
        )
        pat = re.compile(r"^DO_PATCH    = cd .*?\n\tdone\n", re.M | re.S)
        assert len(pat.findall(s)) == 1, "DO_PATCH not found exactly once"
        return pat.sub(lambda m: new, s, count=1)
    edit("Makefile", patch_do_patch)

    # EXTRACT_TAR did nothing when $(BUILD_WORK)/<tree> already existed, so after a version
    # bump a plain `make <pkg>` built the old tree and shipped it under the new version
    # (nghttp2 1.70.0+ios1 was 1.61.0; exiv2, gmime, libpng16 and sqlite3 were also older than
    # their recipes, found 2026-12-06). The tree now records the tarball it came from in
    # .xios-source, and a different tarball wipes and extracts it again. A tree from before
    # this change has no record and is left as it is. The line keeps its leading `-` (make
    # ignores its status), so a mismatch can't simply fail: it re-extracts, and says so.
    def patch_extract_tar(s):
        if ".xios-source" in s:
            return s
        old = (
            "EXTRACT_TAR = -if [ ! -d $(BUILD_WORK)/$(3) ] || [ \"$(4)\" = \"1\" ]; then \\\n"
            "\t\tcd $(BUILD_WORK) && \\\n"
            "\t\ttar -xf $(BUILD_SOURCE)/$(1) && \\\n"
            "\t\tmkdir -p $(3); \\\n"
            "\t\tcp -a $(2)/. $(3); \\\n"
            "\t\trm -rf $(2); \\\n"
            "\tfi\n"
        )
        new = (
            "EXTRACT_TAR = -if [ -f $(BUILD_WORK)/$(3)/.xios-source ] && [ \"$$(cat $(BUILD_WORK)/$(3)/.xios-source)\" != \"$(1)\" ]; then \\\n"
            "\t\techo \"EXTRACT_TAR: $(3) was extracted from $$(cat $(BUILD_WORK)/$(3)/.xios-source), the recipe wants $(1): extracting it again\" >&2; \\\n"
            "\t\trm -rf $(BUILD_WORK)/$(3); \\\n"
            "\tfi; \\\n"
            "\tif [ ! -d $(BUILD_WORK)/$(3) ] || [ \"$(4)\" = \"1\" ]; then \\\n"
            "\t\tcd $(BUILD_WORK) && \\\n"
            "\t\ttar -xf $(BUILD_SOURCE)/$(1) && \\\n"
            "\t\tmkdir -p $(3); \\\n"
            "\t\tcp -a $(2)/. $(3); \\\n"
            "\t\trm -rf $(2); \\\n"
            "\t\techo \"$(1)\" > $(BUILD_WORK)/$(3)/.xios-source; \\\n"
            "\tfi\n"
        )
        assert s.count(old) == 1, "EXTRACT_TAR not found exactly once"
        return s.replace(old, new, 1)
    edit("Makefile", patch_extract_tar)

    # The `setup` target copies macOS-SDK framework headers (FSEvents, Kernel,
    # IOKit, Security, sys/ttydev.h, ...). We provide a real MacOSX.sdk in the
    # image, but keep these copies non-fatal as a safety net for any header a
    # newer SDK might drop.
    edit("Makefile", lambda s: re.sub(r'(\n\t)@(cp -af\s+\$\(MACOSX_SYSROOT\))', r'\1-@\2', s))

    # cctools-port's clang++ defaults to GNU libstdc++ (absent); force Apple libc++.
    def cxxflags(s):
        if "-stdlib=libc++" in s:
            return s
        s = s.replace("CXXFLAGS            := $(CFLAGS)",
                      "CXXFLAGS            := $(CFLAGS) -stdlib=libc++", 1)
        s = s.replace("-Wl,-not_for_dyld_shared_cache",
                      "-Wl,-not_for_dyld_shared_cache -stdlib=libc++", 1)  # LDFLAGS line
        return s
    edit("Makefile", cxxflags)

    # Xcode-26 macOS headers (arpa/inet.h, ...) that setup copies into build_base
    # #include <_bounds.h> (bounds-safety, 2024+). Also copy _bounds.h so they
    # resolve (it only needs sys/cdefs.h, which is present).
    edit("Makefile", lambda s: s.replace(
        "/usr/include/{arpa,bsm,hfs,net,xpc,protocols,netinet,netinet6,servers,timeconv.h,launch.h}",
        "/usr/include/{_bounds.h,arpa,bsm,hfs,net,xpc,protocols,netinet,netinet6,servers,timeconv.h,launch.h}"))

    # dladdr/Dl_info are gated behind `!_POSIX_C_SOURCE || _DARWIN_C_SOURCE`
    # (dlfcn.h:39); define _DARWIN_C_SOURCE globally so dlfcn.h exposes them.
    # (No global -include dlfcn.h -- that regressed C deps like ncurses/libffi.)
    def darwinsrc(s):
        s = s.replace("-D_DARWIN_C_SOURCE -include dlfcn.h", "-D_DARWIN_C_SOURCE")
        if "-D_DARWIN_C_SOURCE" in s:
            return s
        return s.replace("CXXFLAGS            := $(CFLAGS) -stdlib=libc++",
                         "CFLAGS              += -D_DARWIN_C_SOURCE\n"
                         "CXXFLAGS            := $(CFLAGS) -stdlib=libc++", 1)
    edit("Makefile", darwinsrc)

    # Add rootless include path $(BUILD_BASE)$(MEMO_PREFIX)/include (e.g. /var/jb/include for ANGLE/EGL) to CFLAGS/CPPFLAGS
    def patch_rootless_include(s):
        target = "-isystem$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include -isystem$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)$(MEMO_ALT_PREFIX)/include"
        replacement = "-isystem$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include -isystem$(BUILD_BASE)$(MEMO_PREFIX)/include -isystem$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)$(MEMO_ALT_PREFIX)/include"
        if "-isystem$(BUILD_BASE)$(MEMO_PREFIX)/include" not in s:
            s = s.replace(target, replacement)
        return s
    edit("Makefile", patch_rootless_include)

    # The host Swift toolchain for iOS (x11/tools/install-swift-toolchain.sh). Swift
    # recipes use these instead of `xcrun --find swiftc`, which only exists on macOS.
    def patch_swift_toolchain(s):
        if "XIOS_SWIFT_TOOLCHAIN" in s:
            return s
        anchor = "MACOSX_SYSROOT  ?= $(HOME)/cctools/SDK/MacOSX.sdk\n"
        if anchor not in s:
            raise SystemExit("patch_swift_toolchain: Linux MACOSX_SYSROOT line not found in Makefile")
        block = (
            "XIOS_SWIFT_TOOLCHAIN ?= $(HOME)/xios-toolchains/swift-6.4.3\n"
            "XIOS_SWIFTC          ?= $(XIOS_SWIFT_TOOLCHAIN)/bin/ios-swiftc\n"
            "XIOS_SWIFT_SDK       ?= $(XIOS_SWIFT_TOOLCHAIN)/sdk/iPhoneOS27.2.sdk\n"
            "XIOS_SWIFT_HOST_BIN  ?= $(XIOS_SWIFT_TOOLCHAIN)/usr/bin\n"
        )
        return s.replace(anchor, anchor + block, 1)
    edit("Makefile", patch_swift_toolchain)

    # Prevent CMake from leaking host libraries and cmake packages when cross-compiling.
    # Set root path to rootless prefix, restrict search modes, and support older cmake projects.
    def patch_cmake_flags(s):
        if "CMAKE_POLICY_VERSION_MINIMUM" not in s:
            if "CMAKE_FIND_ROOT_PATH_MODE_PACKAGE" in s:
                s = s.replace(
                    "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY",
                    "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \\\n\t-DCMAKE_POLICY_VERSION_MINIMUM=3.5",
                    1,
                )
            else:
                old_cmake = '-DCMAKE_FIND_ROOT_PATH="$(BUILD_BASE)"'
                new_cmake = (
                    '-DCMAKE_FIND_ROOT_PATH="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX);$(BUILD_BASE)$(MEMO_PREFIX);$(BUILD_BASE);$(TARGET_SYSROOT)" \\\n'
                    '\t-DCMAKE_PREFIX_PATH="$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX);$(TARGET_SYSROOT)/usr;$(TARGET_SYSROOT)" \\\n'
                    '\t-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \\\n'
                    '\t-DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \\\n'
                    '\t-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \\\n'
                    '\t-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY \\\n'
                    '\t-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY'
                )
                s = s.replace(old_cmake, new_cmake, 1)
        if "-DCMAKE_AR=" not in s:
            s = s.replace(
                "-DCMAKE_POLICY_VERSION_MINIMUM=3.5",
                "-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \\\n\t-DCMAKE_AR=\"$(shell command -v $(AR))\" \\\n\t-DCMAKE_RANLIB=\"$(shell command -v $(RANLIB))\"",
                1,
            )
        if "-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON" not in s:
            s = s.replace(
                '-DCMAKE_INSTALL_RPATH="$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)"',
                '-DCMAKE_INSTALL_RPATH="$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)" \\\n\t-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON',
                1,
            )
        return s
    edit("Makefile", patch_cmake_flags)

    # Substitute prefix in build_misc pkgconfig stubs (zlib, expat)
    # so rootless targets get prefix=/var/jb/usr instead of bare prefix=/usr.
    # libxml-2.0 is deliberately NOT installed from build_misc: we build libxml2
    # (2.13.x) ourselves and its AFTER_BUILD,copy stages the real .pc. Copying
    # the SDK stub (2.9.12) on every `make setup` clobbered it in build_base.
    def patch_misc_pkgconfig_setup(s):
        old_pattern = r"@for pc in libxml-2\.0 zlib; do.*?done"
        replacement = (
            "@sed -e 's|^prefix=/usr|prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)|' "
            "$(BUILD_MISC)/zlib.pc > $(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/zlib.pc"
        )
        if re.search(old_pattern, s, flags=re.DOTALL):
            s = re.sub(old_pattern, replacement, s, flags=re.DOTALL)
        else:
            target = "@cp -a $(BUILD_MISC)/{libxml-2.0,zlib}.pc $(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig"
            s = s.replace(target, replacement)

        old_expat = r"@sed -e 's\|\^prefix=/usr\|prefix=\$\$\(MEMO_PREFIX\)\$\$\(MEMO_SUB_PREFIX\)\|' \$\$\(BUILD_MISC\)/expat\.pc > \$\$\(BUILD_BASE\)/\$\$\(MEMO_PREFIX\)\$\$\(MEMO_SUB_PREFIX\)/lib/pkgconfig/expat\.pc"
        replacement_expat = (
            "@sed -e 's|^prefix=/usr|prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)|' "
            "$(BUILD_MISC)/expat.pc > $(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/expat.pc"
        )
        if re.search(old_expat, s):
            s = re.sub(old_expat, replacement_expat, s)
        else:
            target_expat = "@cp -a $(BUILD_MISC)/expat.pc $(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig"
            s = s.replace(target_expat, replacement_expat)
        return s
    edit("Makefile", patch_misc_pkgconfig_setup)

    # Run the heavy sysroot `setup` once, not on every make invocation.
    # Upstream `setup` is a prerequisite of every <pkg>-setup and rewrites core
    # build_base headers in place (`sed < SDK/x.h > build_base/x.h`, `sed -i`,
    # re-downloads). With parallel builds, each new `make` truncated headers
    # (stdlib.h, AvailabilityInternal.h, ...) that other lanes' clang processes
    # had mmap'd, crashing them with SIGBUS (exit 135). Parse-time stamp guard
    # (AGENT_GUIDE section 2): the full body reruns only when the stamp is
    # missing or older than the Makefile (i.e. after a common edit changed it).
    def guard_setup_once(s):
        if "xios-setup-full" in s:
            return s
        stamp = "$(BUILD_BASE)/.xios_setup_complete"
        guard = (
            "ifeq ($(shell [ " + stamp + " -nt $(firstword $(MAKEFILE_LIST)) ] && echo 1),1)\n"
            "setup:\n"
            "\t@echo \"Using previously performed setup.\"\n"
            "else\n"
            "setup: xios-setup-full\n"
            "endif\n"
            "\n"
            "xios-setup-full:\n"
        )
        assert s.count("\nsetup:\n") == 1, "setup target not found exactly once"
        s = s.replace("\nsetup:\n", "\n" + guard, 1)
        end = "endif # ($(MEMO_QUIET),1)\n\nclean::"
        assert s.count(end) == 1, "end of setup body not found exactly once"
        s = s.replace(end, "endif # ($(MEMO_QUIET),1)\n\t@touch " + stamp + "\n\nclean::", 1)
        return s
    edit("Makefile", guard_setup_once)

    # libxios-compat for every rootless package (x11/packages/xios-compat; owner 2026-12-21).
    # libSystem's popen() runs /bin/sh, which rootless lacks, and returns an empty stream with no
    # error: build_base's <stdio.h> includes xios-popen.h, which maps popen/pclose to the library
    # and links it by itself where they are used (LC_LINKER_OPTION). Setup builds the library into
    # build_base, so packages need no xios-compat prerequisite for that; PACK then adds
    # libxios-compat1 to every package whose binaries link it. Opt out with MEMO_NO_IOSEXEC, as for
    # libiosexec. Replaces 2026-12-21's static libxios-popen.a (xios-popen-link).
    def xios_compat_link(s):
        # the first version: an archive in LDFLAGS and in setup
        old_ld = re.search(r"ifneq \(\$\(MEMO_PREFIX\),\)\nifeq \(,\$\(findstring roothide,\$\(MEMO_TARGET\)\)\)\n# Xios: popen\(\) through the jailbreak's shell \(xios-popen-link[^\n]*\nLDFLAGS[^\n]*\nendif\nendif\n", s)
        if old_ld:
            s = s.replace(old_ld.group(0), "", 1)
        old_setup = re.search(r"ifneq \(\$\(MEMO_PREFIX\),\)\nifeq \(,\$\(findstring roothide,\$\(MEMO_TARGET\)\)\)\nifneq \(\$\(MEMO_NO_IOSEXEC\),1\)\n\t@# Xios: popen\(\) through the jailbreak's shell \(xios-popen-link.*?endif\nendif\nendif\n\n", s, re.S)
        if old_setup:
            s = s.replace(old_setup.group(0), "", 1)
        if "xios-compat-link" in s:
            return s
        inc = "$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include"
        end = "ifneq ($(MEMO_QUIET),1)\n\t@echo Makeflags: $(MAKEFLAGS)"
        assert s.count(end) == 1, "end of setup body not found"
        body = ("ifneq ($(MEMO_PREFIX),)\nifeq (,$(findstring roothide,$(MEMO_TARGET)))\nifneq ($(MEMO_NO_IOSEXEC),1)\n"
            "\t@# Xios: libxios-compat for every package (xios-compat-link, procursus-common-edits.py)\n"
            "\t@mkdir -p " + inc + "/xios-compat/std\n"
            "\t@cp -f $(XIOS_COMPAT_SRC)/*.h " + inc + "/xios-compat/\n"
            "\t@cp -f $(XIOS_COMPAT_SRC)/std/*.h " + inc + "/xios-compat/std/\n"
            "\t@printf '%s\\n' '/* Xios (procursus-common-edits.py): popen() through the jailbreak shell (libxios-compat). */' "
            "'#include_next <stdio.h>' '#ifndef XIOS_COMPAT_BUILDING' '#include <xios-compat/xios-popen.h>' '#endif' > " + inc + "/stdio.h\n"
            "\t@rm -rf $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/xios-compat $(BUILD_WORK)/xios-compat/setup-obj\n"
            "\t@$(call XIOS_COMPAT_BUILD_LIB,$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX),$(BUILD_WORK)/xios-compat/setup-obj)\n"
            "endif\nendif\nendif\n\n")
        s = s.replace(end, body + end, 1)
        # PACK: Depends on libxios-compat1 where a binary links it.
        anchor = "\tfind $(BUILD_DIST)/$(1)/$(MEMO_PREFIX)/etc -type f -printf '$(MEMO_PREFIX)/etc/%P\\n' | LC_ALL=C sort >> $(BUILD_DIST)/$(1)/DEBIAN/conffiles; \\\n"
        assert s.count(anchor) == 1, "PACK conffiles line not found"
        dep = ("\tif [ \"$(1)\" != libxios-compat1 ] && for f in $$(find $(BUILD_DIST)/$(1) -type f); do \\\n"
               "\t\tcase \"$$(file -ib $$f)\" in *x-mach-binary*) $(OTOOL) -L $$f;; esac; \\\n"
               "\tdone 2>/dev/null | grep -q '@rpath/libxios-compat\\.1\\.dylib'; then \\\n"
               "\t\tif grep -q '^Depends:' $(BUILD_DIST)/$(1)/DEBIAN/control; then \\\n"
               "\t\t\tsed -i 's/^Depends:/Depends: libxios-compat1 (>= $(DEB_XIOS_COMPAT_V)),/' $(BUILD_DIST)/$(1)/DEBIAN/control; \\\n"
               "\t\telse \\\n"
               "\t\t\techo 'Depends: libxios-compat1 (>= $(DEB_XIOS_COMPAT_V))' >> $(BUILD_DIST)/$(1)/DEBIAN/control; \\\n"
               "\t\tfi; \\\n"
               "\tfi; \\\n")
        return s.replace(anchor, dep + anchor, 1)
    edit("Makefile", xios_compat_link)

    # No LTO by default on any build host (owner, 2026-12-22). Procursus turns on -flto=thin
    # when it builds on macOS, so its static archives hold Apple-clang bitcode that no
    # upstream LLVM can compile: every static link on the iPad fails (ipad-toolchain-issues.md
    # P4). LTO stays available with MEMO_FORCE_LTO=1, as on Linux.
    def no_darwin_lto(s):
        darwin = ("ifeq ($(UNAME),Darwin)\n"
                  "OPTIMIZATION_FLAGS += -flto=thin\n"
                  "else ifeq ($(MEMO_FORCE_LTO),1)\n")
        if darwin not in s:
            if "ifeq ($(MEMO_FORCE_LTO),1)\nOPTIMIZATION_FLAGS += -flto=thin\n" in s:
                return s
            raise SystemExit("procursus-common-edits: the Makefile's LTO block changed; no_darwin_lto not applied")
        return s.replace(darwin, "ifeq ($(MEMO_FORCE_LTO),1)\n", 1)
    edit("Makefile", no_darwin_lto)

    # mesa's freedesktop archive 404s for older versions. This is a dead upstream
    # URL, not anything to do with the X server, so every build that reaches mesa
    # needs it -- gtk+3.0 pulls mesa in, and without this the tarball downloads as
    # an error page and the extract dies with "tar: Child returned status 1".
    edit("makefiles/mesa.mk", lambda s: s.replace(
        "https://mesa.freedesktop.org/archive/mesa-$(MESA_VERSION).tar.xz",
        "https://archive.mesa3d.org/older-versions/21.x/mesa-$(MESA_VERSION).tar.xz"))

    # libpng's sourceforge "files" URL 404s for curl; use the direct-download mirror.
    edit("makefiles/libpng16.mk", lambda s: s.replace(
        "https://sourceforge.net/projects/libpng/files/libpng16/$(LIBPNG16_VERSION)/libpng-$(LIBPNG16_VERSION).tar.xz",
        "https://downloads.sourceforge.net/libpng/libpng-$(LIBPNG16_VERSION).tar.xz"))

    # libglu's dead FTP URL -> archive.mesa3d.org HTTPS mirror
    edit("makefiles/libglu.mk", lambda s: s.replace(
        "ftp://ftp.freedesktop.org/pub/mesa/glu/glu-$(LIBGLU_VERSION).tar.xz",
        "https://archive.mesa3d.org/glu/glu-$(LIBGLU_VERSION).tar.xz"))

    # libxcursor.mk EXTRACT_TAR case mismatch on case-sensitive Linux filesystems
    edit("makefiles/libxcursor.mk", lambda s: s.replace(
        ",libXcursor)",
        ",libxcursor)"))

    # Download, resign, repack, and stage ANGLE (GLES via Metal)
    setup_angle(memo_target=memo_target, memo_cfver=memo_cfver)

    # Stage ANGLE egl.pc and glesv2.pc pkg-config metadata and lib symlinks
    setup_angle_pkgconfig(memo_target=memo_target, memo_cfver=memo_cfver)

    # Patch EGL headers for Apple arm64 pointer compatibility
    patch_egl_headers(memo_target=memo_target, memo_cfver=memo_cfver)

    # Stage iOS compatibility header stubs (dma-buf.h, sd-login.h, eglmesaext.h)
    setup_mutter_stubs(memo_target=memo_target, memo_cfver=memo_cfver)

    # Ensure custom entitlements are present in build_misc/entitlements
    setup_entitlements()


def patch_egl_headers(memo_target: str = "iphoneos-arm64-rootless", memo_cfver: str = "1900"):
    """Fix EGLNativeDisplayType on Darwin/Apple arm64 in staged ANGLE headers.

    Khronos eglplatform.h defaults EGLNativeDisplayType to `int` on __APPLE__,
    which breaks modern 64-bit cross-builds (GTK4, Qt, SDL) where display handles
    are pointers (e.g. X Display* or wl_display*).
    """
    for base_dir in [
        pathlib.Path(f"build_base/{memo_target}/{memo_cfver}/var/jb"),
        pathlib.Path(f"build_base/{memo_target}/{memo_cfver}"),
    ]:
        eglplat = base_dir / "include/EGL/eglplatform.h"
        if eglplat.is_file():
            text = eglplat.read_text(encoding="utf-8")
            new_text = re.sub(
                r"(#elif defined\(__APPLE__\)\s*\n\s*)typedef int\s+EGLNativeDisplayType;",
                r"\1typedef void *EGLNativeDisplayType;",
                text,
            )
            if new_text != text:
                eglplat.write_text(new_text, encoding="utf-8")
                print(f"   patched {eglplat} (EGLNativeDisplayType -> void *)")


def setup_angle_pkgconfig(memo_target: str = "iphoneos-arm64-rootless", memo_cfver: str = "1900"):
    """Stage egl.pc and glesv2.pc into build_base pkgconfig and create convenience dylib symlinks."""
    for base_dir in [
        pathlib.Path(f"build_base/{memo_target}/{memo_cfver}/var/jb"),
        pathlib.Path(f"build_base/{memo_target}/{memo_cfver}"),
    ]:
        if not (base_dir / "lib/angle").is_dir():
            continue

        pc_dir = base_dir / "usr/lib/pkgconfig"
        pc_dir.mkdir(parents=True, exist_ok=True)

        egl_pc = pc_dir / "egl.pc"
        egl_content = (
            "prefix=/var/jb/usr\n"
            "includedir=/var/jb/include\n"
            "libdir=/var/jb/lib/angle\n\n"
            "Name: EGL\n"
            "Description: ANGLE EGL (Metal) for iOS\n"
            "Version: 1.5\n"
            "Libs: -L/var/jb/lib/angle -L/var/jb/usr/lib -lEGL\n"
            "Cflags: -I${includedir}\n"
        )
        if not egl_pc.is_file() or egl_pc.read_text(encoding="utf-8") != egl_content:
            egl_pc.write_text(egl_content, encoding="utf-8")
            print(f"   staged {egl_pc}")

        gles_pc = pc_dir / "glesv2.pc"
        gles_content = (
            "prefix=/var/jb/usr\n"
            "includedir=/var/jb/include\n"
            "libdir=/var/jb/lib/angle\n\n"
            "Name: glesv2\n"
            "Description: ANGLE OpenGL ES 2/3 (Metal) for iOS\n"
            "Version: 3.2\n"
            "Libs: -L/var/jb/lib/angle -L/var/jb/usr/lib -lGLESv2\n"
            "Cflags: -I${includedir}\n"
        )
        if not gles_pc.is_file() or gles_pc.read_text(encoding="utf-8") != gles_content:
            gles_pc.write_text(gles_content, encoding="utf-8")
            print(f"   staged {gles_pc}")

        usr_lib = base_dir / "usr/lib"
        usr_lib.mkdir(parents=True, exist_ok=True)
        for lib in ["libEGL.dylib", "libGLESv2.dylib"]:
            target = base_dir / "lib/angle" / lib
            link = usr_lib / lib
            if target.exists() and not link.exists():
                link.symlink_to(f"../../lib/angle/{lib}")
                print(f"   symlinked {link} -> ../../lib/angle/{lib}")


def setup_mutter_stubs(memo_target: str = "iphoneos-arm64-rootless", memo_cfver: str = "1900"):
    """Stage required iOS compatibility headers (<linux/dma-buf.h>, <systemd/sd-login.h>, <EGL/eglmesaext.h>)."""
    for base_dir in [
        pathlib.Path(f"build_base/{memo_target}/{memo_cfver}/var/jb"),
        pathlib.Path(f"build_base/{memo_target}/{memo_cfver}"),
    ]:
        inc_dir = base_dir / "usr/include"
        if not inc_dir.is_dir():
            continue

        egl_inc = base_dir / "include/EGL"
        if egl_inc.is_dir():
            mesaext = egl_inc / "eglmesaext.h"
            if not mesaext.exists():
                mesaext.write_text("/* empty stub for ANGLE on iOS */\n", encoding="utf-8")
                print(f"   staged {mesaext}")

        linux_dir = inc_dir / "linux"
        linux_dir.mkdir(parents=True, exist_ok=True)

        # linux/input-event-codes.h & linux/input.h
        codes = linux_dir / "input-event-codes.h"
        if not codes.exists():
            for candidate in [
                pathlib.Path("build_fixes/linux-input-event-codes.h"),
                pathlib.Path("build_info/linux-input-event-codes.h"),
                pathlib.Path("../jailbreak/x11/linux-build/recipes/build_info/linux-input-event-codes.h"),
            ]:
                if candidate.is_file():
                    shutil.copy2(candidate, codes)
                    print(f"   staged {codes}")
                    break

        inphdr = linux_dir / "input.h"
        if not inphdr.exists():
            for candidate in [
                pathlib.Path("build_fixes/linux-input.h"),
                pathlib.Path("build_info/linux-input.h"),
                pathlib.Path("../jailbreak/x11/linux-build/recipes/build_info/linux-input.h"),
            ]:
                if candidate.is_file():
                    shutil.copy2(candidate, inphdr)
                    print(f"   staged {inphdr}")
                    break

        dmabuf = linux_dir / "dma-buf.h"
        if not dmabuf.exists():
            for candidate in [
                pathlib.Path("build_fixes/linux-dma-buf.h"),
                pathlib.Path("build_info/linux-dma-buf.h"),
                pathlib.Path("../jailbreak/x11/linux-build/recipes/build_info/linux-dma-buf.h"),
            ]:
                if candidate.is_file():
                    shutil.copy2(candidate, dmabuf)
                    print(f"   staged {dmabuf}")
                    break

        sysd_dir = inc_dir / "systemd"
        sysd_dir.mkdir(parents=True, exist_ok=True)
        sdlogin = sysd_dir / "sd-login.h"
        if not sdlogin.exists():
            for candidate in [
                pathlib.Path("build_fixes/systemd-sd-login.h"),
                pathlib.Path("build_info/systemd-sd-login.h"),
                pathlib.Path("../jailbreak/x11/linux-build/recipes/build_info/systemd-sd-login.h"),
            ]:
                if candidate.is_file():
                    shutil.copy2(candidate, sdlogin)
                    print(f"   staged {sdlogin}")
                    break


def setup_entitlements():
    """Ensure custom entitlement XML files are present in build_misc/entitlements."""
    ent_dst = pathlib.Path("build_misc/entitlements")
    ent_dst.mkdir(parents=True, exist_ok=True)
    search_dirs = [
        pathlib.Path("build_info"),
        pathlib.Path("../jailbreak/x11/linux-build/build_info"),
        pathlib.Path("../jailbreak/x11/wayland"),
    ]
    for d in search_dirs:
        if d.is_dir():
            for p in d.glob("*ent.xml"):
                dst_file = ent_dst / p.name
                if not dst_file.exists():
                    print(f"    Copying entitlement {p.name} -> {dst_file}")
                    shutil.copy2(p, dst_file)


def is_macho_signed(path: pathlib.Path) -> bool:
    """Check if a Mach-O file has an LC_CODE_SIGNATURE command."""
    try:
        data = path.read_bytes()
        if len(data) < 32:
            return False
        ncmds = struct.unpack_from("<I", data, 16)[0]
        off = 32
        for _ in range(ncmds):
            cmd, sz = struct.unpack_from("<II", data, off)
            if cmd == 0x1D:  # LC_CODE_SIGNATURE
                return True
            off += sz
        return False
    except Exception:
        return False


def setup_angle(memo_target: str = "iphoneos-arm64-rootless", memo_cfver: str = "1900"):
    """Download, re-sign, repack, and stage the ANGLE package.

    ANGLE requires macOS/Xcode Metal toolchains to compile from source. The reference prebuilt
    deb from upstream carries broken signature bounds on iOS 16. Re-signing with the host ldid
    ensures proper trustcache validation, stages headers/libs into build_base, and serves
    the package via the local LAN repo.
    """
    angle_deb_name = "angle_2.1.0+git20260630.a32d31d+es3-16_iphoneos-arm64.deb"
    angle_url = f"https://repo.maxleiter.com/debs/{angle_deb_name}"

    base_dir = pathlib.Path(f"build_base/{memo_target}/{memo_cfver}/var/jb")
    target_egl = base_dir / "lib/angle/libEGL.dylib"

    # Vendored target runtime libs (libclang_rt.ios.a for openmp) -> $(BUILD_TOOLS)/lib.
    # Done before the ANGLE early return below so it runs on every sync.
    rt_src = pathlib.Path(__file__).resolve().parent / "lib"
    if rt_src.is_dir():
        rt_dst = pathlib.Path("build_tools/lib")
        rt_dst.mkdir(parents=True, exist_ok=True)
        for f in sorted(rt_src.iterdir()):
            if f.is_file() and f.name != "README.md":
                shutil.copy2(f, rt_dst / f.name)
        print(f"    Staged vendored runtime libs into {rt_dst}")

    if target_egl.is_file() and is_macho_signed(target_egl):
        print(f"   (already staged & signed) ANGLE in {base_dir}")
        return

    # Vendor Vala bindings into $(BUILD_TOOLS)/vapi for portable cross-compilation
    print("==> Staging vendored Vala .vapi bindings into build_tools/vapi...")
    vapi_src = pathlib.Path(__file__).resolve().parent / "vapi"
    if vapi_src.is_dir():
        vapi_dst = pathlib.Path("build_tools/vapi")
        vapi_dst.mkdir(parents=True, exist_ok=True)
        shutil.copytree(vapi_src, vapi_dst, dirs_exist_ok=True)
        print(f"    Staged vendored vapis into {vapi_dst}")

    print("==> Setting up, resigning, and staging ANGLE (GLES via Metal)...")
    source_dir = pathlib.Path("build_source")
    source_dir.mkdir(parents=True, exist_ok=True)
    deb_path = source_dir / angle_deb_name

    if not deb_path.is_file():
        print(f"    Downloading {angle_deb_name}...")
        import urllib.request
        urllib.request.urlretrieve(angle_url, deb_path)

    ldid_candidates = [
        shutil.which("ldid"),
        str(pathlib.Path.home() / ".local/bin/ldid"),
        str(pathlib.Path("build_tools/ldid").resolve()),
    ]
    ldid_bin = next((c for c in ldid_candidates if c and os.path.isfile(c) and os.access(c, os.X_OK)), None)
    if not ldid_bin:
        print("Warning: ldid not found; cannot resign ANGLE dylibs.", file=sys.stderr)
        return

    import tempfile
    with tempfile.TemporaryDirectory(prefix="angle-stage-") as tmpdir:
        tmppath = pathlib.Path(tmpdir)
        subprocess.run(["dpkg-deb", "-R", str(deb_path), str(tmppath)], check=True)

        angle_lib_dir = tmppath / "var/jb/lib/angle"
        if angle_lib_dir.is_dir():
            for p in angle_lib_dir.iterdir():
                if p.is_file() and not p.is_symlink() and p.suffix == ".dylib":
                    print(f"    Re-signing {p.name} with ldid -S...")
                    subprocess.run([ldid_bin, "-S", str(p)], check=True)

        dist_dir = pathlib.Path(f"build_dist/{memo_target}/{memo_cfver}/angle")
        dist_dir.mkdir(parents=True, exist_ok=True)
        resigned_deb = dist_dir / angle_deb_name
        subprocess.run(
            ["dpkg-deb", "--root-owner-group", "-Zzstd", "-b", str(tmppath), str(resigned_deb)],
            check=True,
        )
        print(f"    Resigned package built at {resigned_deb}")

        base_dir.mkdir(parents=True, exist_ok=True)
        inc_src = tmppath / "var/jb/include"
        inc_dst = base_dir / "include"
        if inc_src.is_dir():
            inc_dst.mkdir(parents=True, exist_ok=True)
            shutil.copytree(inc_src, inc_dst, dirs_exist_ok=True)

        lib_src = tmppath / "var/jb/lib/angle"
        lib_dst = base_dir / "lib/angle"
        if lib_src.is_dir():
            lib_dst.mkdir(parents=True, exist_ok=True)
            shutil.copytree(lib_src, lib_dst, dirs_exist_ok=True, symlinks=True)

        print(f"    Successfully staged ANGLE into {base_dir}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Toolchain and target fixes for Procursus.")
    parser.add_argument(
        "--target",
        default=os.environ.get("XIOS_MEMO_TARGET", "iphoneos-arm64-rootless"),
        help="Default MEMO_TARGET in Makefile (default: iphoneos-arm64-rootless)",
    )
    parser.add_argument(
        "--cfver",
        default=os.environ.get("XIOS_MEMO_CFVER", "1900"),
        help="Default MEMO_CFVER in Makefile (default: 1900)",
    )
    parser.add_argument(
        "--no-pgp",
        dest="no_pgp",
        action="store_true",
        default=True,
        help="Set NO_PGP ?= 1 in Makefile (default: true)",
    )
    parser.add_argument(
        "--pgp",
        dest="no_pgp",
        action="store_false",
        help="Do not set NO_PGP ?= 1 in Makefile",
    )
    args = parser.parse_args()

    apply_all(
        memo_target=args.target,
        memo_cfver=args.cfver,
        no_pgp=args.no_pgp,
    )
