ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# libqalculate, the math engine behind Qalculate! Needed by noctalia's launcher calculator
# (ROADMAP R29). Library and its definition data only (no qalc CLI, no translations).
# Release tarball; sha256 as published in the GitHub release (2026-10-10).

SUBPROJECTS          += libqalculate
LIBQALCULATE_VERSION := 5.13.2
LIBQALCULATE_SOV     := 23
LIBQALCULATE_SHA256  := 81af6c54018d5cbc9ce4df5a82c3ffb7b195193d72dcabb904f522b69936f3e6
DEB_LIBQALCULATE_V   ?= $(LIBQALCULATE_VERSION)+ios1

libqalculate-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/Qalculate/libqalculate/releases/download/v$(LIBQALCULATE_VERSION)/libqalculate-$(LIBQALCULATE_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,libqalculate-$(LIBQALCULATE_VERSION).tar.gz,$(LIBQALCULATE_SHA256))
	$(call EXTRACT_TAR,libqalculate-$(LIBQALCULATE_VERSION).tar.gz,libqalculate-$(LIBQALCULATE_VERSION),libqalculate)

ifneq ($(wildcard $(BUILD_WORK)/libqalculate/.build_complete),)
libqalculate:
	@echo "Using previously built libqalculate."
else
libqalculate: libqalculate-setup libgmp10 mpfr4 libxml2 curl icu4c
	cd $(BUILD_WORK)/libqalculate && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--disable-static \
		--disable-textport \
		--disable-nls \
		--with-icu \
		--with-libcurl
	+$(MAKE) -C $(BUILD_WORK)/libqalculate
	+$(MAKE) -C $(BUILD_WORK)/libqalculate install \
		DESTDIR="$(BUILD_STAGE)/libqalculate"
	$(call AFTER_BUILD,copy)
endif

libqalculate-package: libqalculate-stage
	rm -rf $(BUILD_DIST)/{libqalculate$(LIBQALCULATE_SOV),libqalculate-data,libqalculate-dev}
	mkdir -p $(BUILD_DIST)/{libqalculate$(LIBQALCULATE_SOV),libqalculate-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libqalculate-data/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	cp -a $(BUILD_STAGE)/libqalculate/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libqalculate.$(LIBQALCULATE_SOV).dylib \
		$(BUILD_DIST)/libqalculate$(LIBQALCULATE_SOV)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libqalculate/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/qalculate \
		$(BUILD_DIST)/libqalculate-data/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	cp -a $(BUILD_STAGE)/libqalculate/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libqalculate.dylib,pkgconfig} \
		$(BUILD_DIST)/libqalculate-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libqalculate/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libqalculate-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(call SIGN,libqalculate$(LIBQALCULATE_SOV),general.xml)
	$(call PACK,libqalculate$(LIBQALCULATE_SOV),DEB_LIBQALCULATE_V)
	$(call PACK,libqalculate-data,DEB_LIBQALCULATE_V)
	$(call PACK,libqalculate-dev,DEB_LIBQALCULATE_V)
	rm -rf $(BUILD_DIST)/{libqalculate$(LIBQALCULATE_SOV),libqalculate-data,libqalculate-dev}

.PHONY: libqalculate libqalculate-package
