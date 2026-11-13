ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

STRAPPROJECTS  += libffi
LIBFFI_VERSION := 3.7.1
DEB_LIBFFI_V   ?= $(LIBFFI_VERSION)+ios4

libffi-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/libffi/libffi/releases/download/v$(LIBFFI_VERSION)/libffi-$(LIBFFI_VERSION).tar.gz)
	$(call EXTRACT_TAR,libffi-$(LIBFFI_VERSION).tar.gz,libffi-$(LIBFFI_VERSION),libffi)
	$(call DO_PATCH,libffi,libffi,-p1)
	# A compile-time prefix: libffi sits under nearly everything, so it takes no libroot dependency.
	sed -i 's|@MEMO_PREFIX@|$(MEMO_PREFIX)|g; s|@MEMO_SUB_PREFIX@|$(MEMO_SUB_PREFIX)|g' $(BUILD_WORK)/libffi/src/closures.c

ifneq ($(wildcard $(BUILD_WORK)/libffi/.build_complete),)
libffi:
	@echo "Using previously built libffi."
else
libffi: libffi-setup
	cd $(BUILD_WORK)/libffi && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS)
	+$(MAKE) -C $(BUILD_WORK)/libffi
	+$(MAKE) -C $(BUILD_WORK)/libffi install \
		DESTDIR=$(BUILD_STAGE)/libffi
	# The closure trampolines: a dylib whose __TEXT is only a header page and a trampoline page.
	$(CC) $(CFLAGS) $(LDFLAGS) -dynamiclib -install_name $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libffi-trampolines.dylib \
		$(BUILD_WORK)/libffi/src/aarch64/trampolines.S \
		-o $(BUILD_STAGE)/libffi/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libffi-trampolines.dylib
	$(call AFTER_BUILD,copy)
endif

libffi-package: libffi-stage
	# libffi.mk Package Structure
	rm -rf $(BUILD_DIST)/libffi{8,-dev}
	mkdir -p $(BUILD_DIST)/libffi{8,-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libffi.mk Prep libffi8
	cp -a $(BUILD_STAGE)/libffi/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libffi.8,libffi-trampolines}.dylib $(BUILD_DIST)/libffi8/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libffi.mk Prep libffi-dev
	cp -a $(BUILD_STAGE)/libffi/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/!(libffi.8.dylib|libffi-trampolines.dylib) $(BUILD_DIST)/libffi-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libffi/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{include,share} $(BUILD_DIST)/libffi-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	# libffi.mk Sign
	$(call SIGN,libffi8,general.xml)

	# libffi.mk Make .debs
	$(call PACK,libffi8,DEB_LIBFFI_V)
	$(call PACK,libffi-dev,DEB_LIBFFI_V)

	# libffi.mk Build cleanup
	rm -rf $(BUILD_DIST)/libffi{8,-dev}

.PHONY: libffi libffi-package
