ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

STRAPPROJECTS += zstd
ZSTD_VERSION  := 1.6.0
DEB_ZSTD_V    ?= $(ZSTD_VERSION)+ios1

zstd-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/facebook/zstd/releases/download/v$(ZSTD_VERSION)/zstd-$(ZSTD_VERSION).tar.zst{$(comma).sig$(comma).sha256})
	$(call CHECKSUM_VERIFY,sha256,zstd-$(ZSTD_VERSION).tar.zst)
	$(call PGP_VERIFY,zstd-$(ZSTD_VERSION).tar.zst)
	$(call EXTRACT_TAR,zstd-$(ZSTD_VERSION).tar.zst,zstd-$(ZSTD_VERSION),zstd)
	mkdir -p $(BUILD_WORK)/zstd/build/cmake/build

ifneq ($(wildcard $(BUILD_WORK)/zstd/.build_complete),)
zstd:
	@echo "Using previously built zstd."
else
zstd: zstd-setup lz4 xz zlib
	cd $(BUILD_WORK)/zstd/build/cmake/build && cmake .. -G Ninja \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
		-DZSTD_BUILD_SHARED=ON \
		-DZSTD_BUILD_STATIC=ON \
		-DZSTD_BUILD_PROGRAMS=ON \
		-DZSTD_BUILD_TESTS=OFF \
		-DZSTD_LEGACY_SUPPORT=ON \
		-DZSTD_MULTITHREAD_SUPPORT=ON \
		-DZSTD_ZLIB_SUPPORT=ON \
		-DZSTD_LZMA_SUPPORT=ON \
		-DZSTD_LZ4_SUPPORT=ON
	+ninja -C $(BUILD_WORK)/zstd/build/cmake/build
	+DESTDIR="$(BUILD_STAGE)/zstd" ninja -C $(BUILD_WORK)/zstd/build/cmake/build install
	$(call AFTER_BUILD,copy)
endif

zstd-package: zstd-stage
	# zstd.mk Package Structure
	rm -rf $(BUILD_DIST)/zstd \
		$(BUILD_DIST)/libzstd{1,-dev}
	mkdir -p $(BUILD_DIST)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX) \
		$(BUILD_DIST)/libzstd{1,-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# zstd.mk Prep zstd
	cp -a $(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	if [ -d "$(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share" ]; then \
		cp -a $(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share $(BUILD_DIST)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX); \
	fi

	# zstd.mk Prep libzstd1
	cp -a $(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libzstd.1*.dylib $(BUILD_DIST)/libzstd1/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# zstd.mk Prep libzstd-dev
	cp -a $(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{pkgconfig,libzstd.{a,dylib}} $(BUILD_DIST)/libzstd-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	if [ -d "$(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/cmake" ]; then \
		cp -a $(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/cmake $(BUILD_DIST)/libzstd-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/; \
	fi
	cp -a $(BUILD_STAGE)/zstd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include $(BUILD_DIST)/libzstd-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	# zstd.mk Sign
	$(call SIGN,zstd,general.xml)
	$(call SIGN,libzstd1,general.xml)

	# zstd.mk Make .debs
	$(call PACK,zstd,DEB_ZSTD_V)
	$(call PACK,libzstd1,DEB_ZSTD_V)
	$(call PACK,libzstd-dev,DEB_ZSTD_V)

	# zstd.mk Build cleanup
	rm -rf $(BUILD_DIST)/zstd \
		$(BUILD_DIST)/libzstd{1,-dev}

.PHONY: zstd zstd-package
