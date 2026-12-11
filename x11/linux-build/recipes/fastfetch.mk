ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# fastfetch, the system information tool (owner's request, 2026-12-11: the CachyOS fish
# config in the fish package runs it as its greeting). Upstream's Apple support is macOS
# only; port patch 0001 gives it an iOS source and framework list (see the patch header).
# Replaces the build the iPad had from a third-party repo (wiki.qaq.fastfetch).
# ENABLE_WORDEXP=OFF: Darwin's wordexp runs /bin/sh, which iOS lacks; glob(3) is used instead.
# Not built: image logos, Lua, Vulkan, SQLite package counts (macOS package managers only).
SUBPROJECTS       += fastfetch
FASTFETCH_VERSION := 2.72.0
FASTFETCH_SHA256  := 7d5964e7e91a2bc04725cf8fb7f4b0481d528e797dbf2ef60a095cc1b82123e7
DEB_FASTFETCH_V   ?= $(FASTFETCH_VERSION)+ios2

fastfetch-setup: setup
	$(call GITHUB_ARCHIVE,fastfetch-cli,fastfetch,$(FASTFETCH_VERSION),$(FASTFETCH_VERSION))
	$(call CHECKSUM_VERIFY,sha256,fastfetch-$(FASTFETCH_VERSION).tar.gz,$(FASTFETCH_SHA256))
	$(call EXTRACT_TAR,fastfetch-$(FASTFETCH_VERSION).tar.gz,fastfetch-$(FASTFETCH_VERSION),fastfetch)
	$(call DO_PATCH,fastfetch,fastfetch,-p1)

ifneq ($(wildcard $(BUILD_WORK)/fastfetch/.build_complete),)
fastfetch:
	@echo "Using previously built fastfetch."
else
fastfetch: fastfetch-setup
	mkdir -p $(BUILD_WORK)/fastfetch/build
	cd $(BUILD_WORK)/fastfetch/build && cmake .. \
		-G Ninja \
		$(DEFAULT_CMAKE_FLAGS) \
		-DFF_XIOS=ON \
		-DTARGET_DIR_ROOT=$(MEMO_PREFIX) \
		-DTARGET_DIR_HOME=$(MEMO_PREFIX)/var \
		-DENABLE_WORDEXP=OFF \
		-DSET_TWEAK=OFF \
		-DBUILD_FLASHFETCH=OFF \
		-DENABLE_LTO=OFF \
		-DENABLE_LUA=OFF \
		-DENABLE_LIBZFS=OFF \
		-DENABLE_VULKAN=OFF \
		-DENABLE_SQLITE3=OFF \
		-DENABLE_IMAGE_LOGO=OFF \
		-DINSTALL_LICENSE=OFF
	+ninja -C $(BUILD_WORK)/fastfetch/build
	+DESTDIR="$(BUILD_STAGE)/fastfetch" ninja -C $(BUILD_WORK)/fastfetch/build install
	$(call AFTER_BUILD)
endif

fastfetch-package: fastfetch-stage
	rm -rf $(BUILD_DIST)/fastfetch
	mkdir -p $(BUILD_DIST)/fastfetch
	cp -a $(BUILD_STAGE)/fastfetch/. $(BUILD_DIST)/fastfetch
	$(call SIGN,fastfetch,general.xml)
	$(call PACK,fastfetch,DEB_FASTFETCH_V)
	rm -rf $(BUILD_DIST)/fastfetch

.PHONY: fastfetch fastfetch-package
