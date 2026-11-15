ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += wavpack
WAVPACK_VERSION := 5.8.1
DEB_WAVPACK_V   ?= $(WAVPACK_VERSION)+ios1

wavpack-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/wavpack-$(WAVPACK_VERSION).tar.xz,https://github.com/dbry/WavPack/releases/download/$(WAVPACK_VERSION)/wavpack-$(WAVPACK_VERSION).tar.xz)
	$(call EXTRACT_TAR,wavpack-$(WAVPACK_VERSION).tar.xz,wavpack-$(WAVPACK_VERSION),wavpack)

ifneq ($(wildcard $(BUILD_WORK)/wavpack/.build_complete),)
wavpack:
	@echo "Using previously built wavpack."
else
wavpack: wavpack-setup
	cd $(BUILD_WORK)/wavpack && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS)
	+$(MAKE) -C $(BUILD_WORK)/wavpack
	+$(MAKE) -C $(BUILD_WORK)/wavpack install \
		DESTDIR=$(BUILD_STAGE)/wavpack
	$(call AFTER_BUILD,copy)
endif

wavpack-package: wavpack-stage
	# wavpack.mk Package Structure
	rm -rf $(BUILD_DIST)/libwavpack1 $(BUILD_DIST)/libwavpack-dev $(BUILD_DIST)/wavpack
	mkdir -p $(BUILD_DIST)/libwavpack1 $(BUILD_DIST)/libwavpack-dev $(BUILD_DIST)/wavpack

	# wavpack.mk Prep libwavpack-dev
	cp -a $(BUILD_STAGE)/wavpack/. $(BUILD_DIST)/libwavpack-dev

	# wavpack.mk Prep libwavpack1
	mkdir -p $(BUILD_DIST)/libwavpack1/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libwavpack-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libwavpack.[0-9]*.dylib $(BUILD_DIST)/libwavpack1/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/

	# wavpack.mk Prep wavpack
	mkdir -p $(BUILD_DIST)/wavpack/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	mv $(BUILD_DIST)/libwavpack-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/wavpack/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/
	-mv $(BUILD_DIST)/libwavpack-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man $(BUILD_DIST)/wavpack/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/
	rm -f $(BUILD_DIST)/libwavpack-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libwavpack-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# wavpack.mk Sign
	$(call SIGN,libwavpack1,general.xml)
	$(call SIGN,wavpack,general.xml)

	# wavpack.mk Make .debs
	$(call PACK,libwavpack1,DEB_WAVPACK_V)
	$(call PACK,libwavpack-dev,DEB_WAVPACK_V)
	$(call PACK,wavpack,DEB_WAVPACK_V)

	# wavpack.mk Build cleanup
	rm -rf $(BUILD_DIST)/libwavpack1 $(BUILD_DIST)/libwavpack-dev $(BUILD_DIST)/wavpack

.PHONY: wavpack wavpack-package
