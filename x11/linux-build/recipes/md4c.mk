ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# md4c, a CommonMark parser in C (libmd4c, libmd4c-html, md2html). Needed by noctalia
# (ROADMAP R29, niri-noctalia.md) for notification and changelog markdown. GitHub archive,
# sha256 fetched 2026-12-08 (upstream publishes none).

SUBPROJECTS    += md4c
MD4C_VERSION   := 0.6.0
MD4C_SHA256    := 4d151298125a81da3b2efa2e0eed8bdb7a9318569804e4fa4d7a2375ab83ef70
DEB_MD4C_V     ?= $(MD4C_VERSION)+ios1

md4c-setup: setup
	$(call GITHUB_ARCHIVE,mity,md4c,$(MD4C_VERSION),v$(MD4C_VERSION))
	$(call CHECKSUM_VERIFY,sha256,md4c-$(MD4C_VERSION).tar.gz,$(MD4C_SHA256))
	$(call EXTRACT_TAR,md4c-$(MD4C_VERSION).tar.gz,md4c-$(MD4C_VERSION),md4c)

ifneq ($(wildcard $(BUILD_WORK)/md4c/.build_complete),)
md4c:
	@echo "Using previously built md4c."
else
md4c: md4c-setup
	cd $(BUILD_WORK)/md4c && cmake -B build . \
		$(DEFAULT_CMAKE_FLAGS) \
		-DBUILD_SHARED_LIBS=ON \
		-DBUILD_HTML_LIBRARY=ON \
		-DBUILD_MD2HTML_EXECUTABLE=ON
	+$(MAKE) -C $(BUILD_WORK)/md4c/build
	+$(MAKE) -C $(BUILD_WORK)/md4c/build install \
		DESTDIR="$(BUILD_STAGE)/md4c"
	$(call AFTER_BUILD,copy)
endif

md4c-package: md4c-stage
	rm -rf $(BUILD_DIST)/{libmd4c0,libmd4c-html0,libmd4c-dev,md4c-tools}
	mkdir -p $(BUILD_DIST)/{libmd4c0,libmd4c-html0,libmd4c-dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/md4c-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/md4c/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libmd4c.0*.dylib \
		$(BUILD_DIST)/libmd4c0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/md4c/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libmd4c-html.0*.dylib \
		$(BUILD_DIST)/libmd4c-html0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/md4c/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/{libmd4c.dylib,libmd4c-html.dylib,pkgconfig,cmake} \
		$(BUILD_DIST)/libmd4c-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/md4c/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/libmd4c-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/md4c/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin \
		$(BUILD_DIST)/md4c-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	-cp -a $(BUILD_STAGE)/md4c/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share \
		$(BUILD_DIST)/md4c-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(call SIGN,libmd4c0,general.xml)
	$(call SIGN,libmd4c-html0,general.xml)
	$(call SIGN,md4c-tools,general.xml)
	$(call PACK,libmd4c0,DEB_MD4C_V)
	$(call PACK,libmd4c-html0,DEB_MD4C_V)
	$(call PACK,libmd4c-dev,DEB_MD4C_V)
	$(call PACK,md4c-tools,DEB_MD4C_V)
	rm -rf $(BUILD_DIST)/{libmd4c0,libmd4c-html0,libmd4c-dev,md4c-tools}

.PHONY: md4c md4c-package
