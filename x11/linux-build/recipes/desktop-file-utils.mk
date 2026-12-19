ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# desktop-file-utils (freedesktop.org): update-desktop-database, desktop-file-validate,
# desktop-file-install/-edit.
#
# Why (2026-12-09, x11/docs/handoff/niri-noctalia.md "Session 8"): GLib's GDesktopAppInfo
# learns which application opens a MIME type only from share/applications/mimeinfo.cache
# (plus mimeapps.list); it never reads MimeType= lines itself. Nothing on the iPad wrote that
# cache, so every GIO program (Luciole, Nautilus, `gio open`) found no default application for
# any file ("handler lookup failed"). The postinst writes the cache, and the dpkg file trigger
# rewrites it whenever a package changes share/applications, as Debian's package does.
# The existing `command -v update-desktop-database` calls in other postinsts start working too.
#
# Plain C on GLib/GIO; no port patches needed. Source: the freedesktop.org release tarball,
# sha256 as fetched 2026-12-09.

SUBPROJECTS               += desktop-file-utils
DESKTOP-FILE-UTILS_VERSION := 0.29
DESKTOP-FILE-UTILS_SHA256  := 661f225be4c667abc4962f075717db4252b63c84480f6d37b26050d029da8fa0
DEB_DESKTOP-FILE-UTILS_V   ?= $(DESKTOP-FILE-UTILS_VERSION)+ios1

desktop-file-utils-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.freedesktop.org/software/desktop-file-utils/releases/desktop-file-utils-$(DESKTOP-FILE-UTILS_VERSION).tar.xz)
	$(call CHECKSUM_VERIFY,sha256,desktop-file-utils-$(DESKTOP-FILE-UTILS_VERSION).tar.xz,$(DESKTOP-FILE-UTILS_SHA256))
	$(call EXTRACT_TAR,desktop-file-utils-$(DESKTOP-FILE-UTILS_VERSION).tar.xz,desktop-file-utils-$(DESKTOP-FILE-UTILS_VERSION),desktop-file-utils)
	rm -rf $(BUILD_WORK)/desktop-file-utils/build
	mkdir -p $(BUILD_WORK)/desktop-file-utils/build
	printf '%s\n' \
		"[host_machine]" \
		"system = 'darwin'" \
		"cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'" \
		"cpu = '$(MEMO_ARCH)'" \
		"endian = 'little'" \
		"[properties]" \
		"root = '$(BUILD_BASE)'" \
		"needs_exe_wrapper = true" \
		"[built-in options]" \
		"prefix = '$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'" \
		"sysconfdir = '$(MEMO_PREFIX)/etc'" \
		"localstatedir = '$(MEMO_PREFIX)/var'" \
		"[binaries]" \
		"c = '$(CC)'" \
		"pkg-config = '$(BUILD_TOOLS)/cross-pkg-config'" > $(BUILD_WORK)/desktop-file-utils/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/desktop-file-utils/.build_complete),)
desktop-file-utils:
	@echo "Using previously built desktop-file-utils."
else
desktop-file-utils: desktop-file-utils-setup glib2.0
	cd $(BUILD_WORK)/desktop-file-utils/build && \
	meson \
		--cross-file cross.txt \
		--buildtype=release \
		..
	+ninja -C $(BUILD_WORK)/desktop-file-utils/build
	+DESTDIR="$(BUILD_STAGE)/desktop-file-utils" ninja -C $(BUILD_WORK)/desktop-file-utils/build install
	$(call AFTER_BUILD)
endif

desktop-file-utils-package: desktop-file-utils-stage
	rm -rf $(BUILD_DIST)/desktop-file-utils
	mkdir -p $(BUILD_DIST)/desktop-file-utils
	cp -a $(BUILD_STAGE)/desktop-file-utils/. $(BUILD_DIST)/desktop-file-utils/
	$(call SIGN,desktop-file-utils,general.xml)
	$(call PACK,desktop-file-utils,DEB_DESKTOP-FILE-UTILS_V)
	rm -rf $(BUILD_DIST)/desktop-file-utils

.PHONY: desktop-file-utils desktop-file-utils-package
