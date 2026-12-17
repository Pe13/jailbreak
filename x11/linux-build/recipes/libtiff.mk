ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS     += libtiff
LIBTIFF_VERSION := 4.7.2
# libtiff.6 since 4.5.0. A Procursus package that still links libtiff.5 has to be rebuilt, as libgd was.
DEB_LIBTIFF_V   ?= $(LIBTIFF_VERSION)+ios1

libtiff-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE), \
		https://download.osgeo.org/libtiff/tiff-$(LIBTIFF_VERSION).tar.gz)
	$(call EXTRACT_TAR,tiff-$(LIBTIFF_VERSION).tar.gz,tiff-$(LIBTIFF_VERSION),libtiff)

ifneq ($(wildcard $(BUILD_WORK)/libtiff/.build_complete),)
libtiff:
	@echo "Using previously built libtiff."
else
libtiff: libtiff-setup libjpeg-turbo libwebp xz zlib zstd
	cd $(BUILD_WORK)/libtiff && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--enable-webp \
		--disable-jbig \
		--disable-lerc \
		--disable-libdeflate \
		--disable-opengl \
		--disable-sphinx \
		--disable-tests \
		--disable-contrib \
		--with-lzma-lib-dir=$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)$(MEMO_ALT_PREFIX)/lib \
		--with-lzma-include-dir=$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)$(MEMO_ALT_PREFIX)/include
	+$(MAKE) -C $(BUILD_WORK)/libtiff
	+$(MAKE) -C $(BUILD_WORK)/libtiff install \
		DESTDIR="$(BUILD_STAGE)/libtiff"
	$(call AFTER_BUILD,copy)
endif

libtiff-package: libtiff-stage
	# libtiff.mk Package Structure
	rm -rf $(BUILD_DIST)/libtiff{-dev,-doc,-tools,6,xx6}
	mkdir -p \
		$(BUILD_DIST)/libtiff-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib,share/man} \
		$(BUILD_DIST)/libtiff-doc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share \
		$(BUILD_DIST)/libtiff-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man \
		$(BUILD_DIST)/libtiff{6,xx6}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libtiff.mk Prep libtiff-dev
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include $(BUILD_DIST)/libtiff-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libtiff{,xx}.{a,la,dylib} $(BUILD_DIST)/libtiff-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig $(BUILD_DIST)/libtiff-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man3 $(BUILD_DIST)/libtiff-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man

	# libtiff.mk Prep libtiff-doc
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/doc $(BUILD_DIST)/libtiff-doc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share

	# libtiff.mk Prep libtiff-tools
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/libtiff-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1 $(BUILD_DIST)/libtiff-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man

	# libtiff.mk Prep libtiff6
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libtiff.*.dylib $(BUILD_DIST)/libtiff6/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# libtiff.mk Prep libtiffxx6
	cp -a $(BUILD_STAGE)/libtiff/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libtiffxx.*.dylib $(BUILD_DIST)/libtiffxx6/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib


	# libtiff.mk Sign
	$(call SIGN,libtiff-dev,general.xml)
	$(call SIGN,libtiff-tools,general.xml)
	$(call SIGN,libtiff6,general.xml)
	$(call SIGN,libtiffxx6,general.xml)

	# libtiff.mk Make .debs
	$(call PACK,libtiff-dev,DEB_LIBTIFF_V)
	$(call PACK,libtiff-doc,DEB_LIBTIFF_V)
	$(call PACK,libtiff-tools,DEB_LIBTIFF_V)
	$(call PACK,libtiff6,DEB_LIBTIFF_V)
	$(call PACK,libtiffxx6,DEB_LIBTIFF_V)

	# libtiff.mk Build cleanup
	rm -rf $(BUILD_DIST)/libtiff{-dev,-doc,-tools,6,xx6}

.PHONY: libtiff libtiff-package
