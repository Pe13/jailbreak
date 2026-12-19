ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Highway, Google's portable SIMD library (NEON on arm64). Needed by libjxl (ROADMAP R29,
# noctalia). Release tarball; sha256 as published in the GitHub release (2026-04-23).

SUBPROJECTS     += highway
HIGHWAY_VERSION := 1.4.0
HIGHWAY_SHA256  := 36f672ab48ddb3c8555e9e89e16fe400cd7d16c6eb455a1a3d0c146a63ababdc
DEB_HIGHWAY_V   ?= $(HIGHWAY_VERSION)+ios1

highway-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/google/highway/releases/download/$(HIGHWAY_VERSION)/highway-$(HIGHWAY_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,highway-$(HIGHWAY_VERSION).tar.gz,$(HIGHWAY_SHA256))
	$(call EXTRACT_TAR,highway-$(HIGHWAY_VERSION).tar.gz,highway-$(HIGHWAY_VERSION),highway)

ifneq ($(wildcard $(BUILD_WORK)/highway/.build_complete),)
highway:
	@echo "Using previously built highway."
else
highway: highway-setup
	cd $(BUILD_WORK)/highway && cmake -B build . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		-DBUILD_TESTING=OFF \
		-DHWY_ENABLE_TESTS=OFF \
		-DHWY_ENABLE_EXAMPLES=OFF \
		-DHWY_ENABLE_CONTRIB=ON \
		-DHWY_ENABLE_INSTALL=ON
	+$(MAKE) -C $(BUILD_WORK)/highway/build
	+$(MAKE) -C $(BUILD_WORK)/highway/build install \
		DESTDIR="$(BUILD_STAGE)/highway"
	$(call AFTER_BUILD,copy)
endif

highway-package: highway-stage
	rm -rf $(BUILD_DIST)/{libhwy1,libhwy-dev}
	mkdir -p $(BUILD_DIST)/{libhwy1,libhwy-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/highway/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libhwy*.1*.dylib \
		$(BUILD_DIST)/libhwy1/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/highway/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libhwy.dylib,libhwy_contrib.dylib,pkgconfig,cmake} \
		$(BUILD_DIST)/libhwy-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/highway/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libhwy-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(call SIGN,libhwy1,general.xml)
	$(call PACK,libhwy1,DEB_HIGHWAY_V)
	$(call PACK,libhwy-dev,DEB_HIGHWAY_V)
	rm -rf $(BUILD_DIST)/{libhwy1,libhwy-dev}

.PHONY: highway highway-package
