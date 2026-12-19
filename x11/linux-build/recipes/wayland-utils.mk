ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# wayland-utils: wayland-info, which lists the globals (and their versions) a compositor offers
# to a client: the first thing to run when a client says a protocol is missing.
# The tarball is pinned by sha256 (taken from gitlab.freedesktop.org 2026-12-07).

SUBPROJECTS              += wayland-utils
WAYLAND-UTILS_VERSION    := 1.3.0
DEB_WAYLAND-UTILS_V      ?= $(WAYLAND-UTILS_VERSION)+ios2
WAYLAND-UTILS_SHA256     := a39d0e65617c6ae186d768c223f57060a3a435f6f9f02d03074f945313bfcf0d
WAYLAND-UTILS_TARBALL    := wayland-utils-$(WAYLAND-UTILS_VERSION).tar.xz

wayland-utils-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://gitlab.freedesktop.org/wayland/wayland-utils/-/releases/$(WAYLAND-UTILS_VERSION)/downloads/$(WAYLAND-UTILS_TARBALL))
	if ! echo "$(WAYLAND-UTILS_SHA256)  $(BUILD_SOURCE)/$(WAYLAND-UTILS_TARBALL)" | sha256sum -c --status -; then \
		echo "ERROR: $(WAYLAND-UTILS_TARBALL) checksum mismatch, removing it for a refetch" >&2; \
		rm -f "$(BUILD_SOURCE)/$(WAYLAND-UTILS_TARBALL)"; \
		exit 1; \
	fi
	$(call EXTRACT_TAR,$(WAYLAND-UTILS_TARBALL),wayland-utils-$(WAYLAND-UTILS_VERSION),wayland-utils)
	rm -rf $(BUILD_WORK)/wayland-utils/build && mkdir -p $(BUILD_WORK)/wayland-utils/build
	echo -e "[host_machine]\n \
	system = 'darwin'\n \
	cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'\n \
	cpu = '$(MEMO_ARCH)'\n \
	endian = 'little'\n \
	[properties]\n \
	root = '$(BUILD_BASE)'\n \
	needs_exe_wrapper = true\n \
	[built-in options]\n \
	prefix ='$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'\n \
	[binaries]\n \
	c = '$(CC)'\n \
	cpp = '$(CXX)'\n \
	pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'\n" > $(BUILD_WORK)/wayland-utils/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/wayland-utils/.build_complete),)
wayland-utils:
	@echo "Using previously built wayland-utils."
else
wayland-utils: wayland-utils-setup wayland libdrm
	# wayland-info's meson.build runs the native wayland-scanner (same trick as grim).
	# -Ddrm=enabled: libdrm 2.4.120+ios3 has drmGetFormatModifierVendor/Name (libdrm's own code) and
	# drmGetDeviceNameFromFd (NULL: iOS has no DRM device), so dmabuf modifiers print by name.
	cd $(BUILD_WORK)/wayland-utils/build && \
		printf "[binaries]\npkgconfig = 'pkg-config'\n[built-in options]\npkg_config_path = ['$(WAYLAND_NATIVE_ROOT)/lib/pkgconfig']\n" > native.txt && \
		PATH="$(WAYLAND_NATIVE_ROOT)/bin:$$PATH" meson \
		--cross-file cross.txt \
		--native-file native.txt \
		--buildtype=release \
		-Ddrm=enabled \
		..
	+PATH="$(WAYLAND_NATIVE_ROOT)/bin:$$PATH" ninja -C $(BUILD_WORK)/wayland-utils/build
	+DESTDIR="$(BUILD_STAGE)/wayland-utils" ninja -C $(BUILD_WORK)/wayland-utils/build install
	$(call AFTER_BUILD,copy)
endif

wayland-utils-package: wayland-utils-stage
	# wayland-utils.mk Package Structure
	rm -rf $(BUILD_DIST)/wayland-utils

	# wayland-utils.mk Prep wayland-utils
	cp -a $(BUILD_STAGE)/wayland-utils $(BUILD_DIST)

	# wayland-utils.mk Sign (a plain Wayland client: no GPU entitlements needed)
	$(call SIGN,wayland-utils,general.xml)

	# wayland-utils.mk Make .debs
	$(call PACK,wayland-utils,DEB_WAYLAND-UTILS_V)

	# wayland-utils.mk Build cleanup
	rm -rf $(BUILD_DIST)/wayland-utils

.PHONY: wayland-utils wayland-utils-package
