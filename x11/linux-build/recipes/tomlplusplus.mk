ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# toml++ (TOML parser for C++17), installed header-only with its pkg-config file. Needed by
# noctalia (ROADMAP R29, niri-noctalia.md). GitHub archive, sha256 fetched 2026-12-08.

SUBPROJECTS          += tomlplusplus
TOMLPLUSPLUS_VERSION := 3.5.1
TOMLPLUSPLUS_SHA256  := 4821c769370a6489b6a37814f16f3769eee0f2e733a5c129d5d99e2515a95c2b
DEB_TOMLPLUSPLUS_V   ?= $(TOMLPLUSPLUS_VERSION)+ios1

tomlplusplus-setup: setup
	$(call GITHUB_ARCHIVE,marzer,tomlplusplus,$(TOMLPLUSPLUS_VERSION),v$(TOMLPLUSPLUS_VERSION))
	$(call CHECKSUM_VERIFY,sha256,tomlplusplus-$(TOMLPLUSPLUS_VERSION).tar.gz,$(TOMLPLUSPLUS_SHA256))
	$(call EXTRACT_TAR,tomlplusplus-$(TOMLPLUSPLUS_VERSION).tar.gz,tomlplusplus-$(TOMLPLUSPLUS_VERSION),tomlplusplus)
	rm -rf $(BUILD_WORK)/tomlplusplus/build && mkdir -p $(BUILD_WORK)/tomlplusplus/build
	echo -e "[host_machine]\n \
	system = 'darwin'\n \
	cpu_family = '$(shell echo $(GNU_HOST_TRIPLE) | cut -d- -f1)'\n \
	cpu = '$(MEMO_ARCH)'\n \
	endian = 'little'\n \
	[properties]\n \
	needs_exe_wrapper = true\n \
	[built-in options]\n \
	prefix ='$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)'\n \
	[binaries]\n \
	c = '$(CC)'\n \
	cpp = '$(CXX)'\n \
	pkgconfig = '$(BUILD_TOOLS)/cross-pkg-config'\n" > $(BUILD_WORK)/tomlplusplus/build/cross.txt

ifneq ($(wildcard $(BUILD_WORK)/tomlplusplus/.build_complete),)
tomlplusplus:
	@echo "Using previously built tomlplusplus."
else
tomlplusplus: tomlplusplus-setup
	cd $(BUILD_WORK)/tomlplusplus/build && meson \
		--cross-file cross.txt \
		--buildtype=release \
		-Dbuild_lib=false \
		-Dbuild_tests=false \
		-Dbuild_examples=false \
		-Dbuild_tt=false \
		-Dgenerate_cmake_config=true \
		-Dregenerate=false \
		..
	+ninja -C $(BUILD_WORK)/tomlplusplus/build
	+DESTDIR="$(BUILD_STAGE)/tomlplusplus" ninja -C $(BUILD_WORK)/tomlplusplus/build install
	$(call AFTER_BUILD,copy)
endif

tomlplusplus-package: tomlplusplus-stage
	rm -rf $(BUILD_DIST)/libtomlplusplus-dev
	mkdir -p $(BUILD_DIST)/libtomlplusplus-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/tomlplusplus/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/. \
		$(BUILD_DIST)/libtomlplusplus-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	# Headers only: nothing to sign.
	$(call PACK,libtomlplusplus-dev,DEB_TOMLPLUSPLUS_V)
	rm -rf $(BUILD_DIST)/libtomlplusplus-dev

.PHONY: tomlplusplus tomlplusplus-package
