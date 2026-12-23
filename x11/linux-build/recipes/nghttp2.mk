ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Override for the GNOME track: upstream's recipe also builds nghttp2's app tools, which
# pull in nghttp3 + ngtcp2 (HTTP/3), and nghttp3 fails to cross-compile (std::invoke_result_t
# needs C++17). libsoup only links libnghttp2, so this builds `--enable-lib-only` instead.

SUBPROJECTS     += nghttp2
NGHTTP2_VERSION := 1.72.0
DEB_NGHTTP2_V   ?= $(NGHTTP2_VERSION)+ios1

nghttp2-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/nghttp2/nghttp2/releases/download/v$(NGHTTP2_VERSION)/nghttp2-$(NGHTTP2_VERSION).tar.xz)
	# Stale-tree guard (same as libxml2): EXTRACT_TAR no-ops when build_work/nghttp2 exists,
	# so the 1.61.0 tree left from before the bump was shipped as 1.70.0+ios1. (Only runs when
	# setup runs, i.e. not while .build_complete exists: use rebuild-nghttp2-package.)
	if [ -d $(BUILD_WORK)/nghttp2 ] && ! grep -q "^PACKAGE_VERSION='$(NGHTTP2_VERSION)'" $(BUILD_WORK)/nghttp2/configure 2>/dev/null; then \
		echo "nghttp2: stale source tree in build_work (not $(NGHTTP2_VERSION)), wiping"; \
		rm -rf $(BUILD_WORK)/nghttp2 $(BUILD_STAGE)/nghttp2; \
	fi
	$(call EXTRACT_TAR,nghttp2-$(NGHTTP2_VERSION).tar.xz,nghttp2-$(NGHTTP2_VERSION),nghttp2)
	$(call DO_PATCH,nghttp2,nghttp2,-p1)

ifneq ($(wildcard $(BUILD_WORK)/nghttp2/.build_complete),)
nghttp2:
	@echo "Using previously built nghttp2."
else
nghttp2: nghttp2-setup
	cd $(BUILD_WORK)/nghttp2; \
	autoconf; \
	./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--disable-dependency-tracking \
		--enable-lib-only \
		--without-systemd \
		--enable-python-bindings=no
	+$(MAKE) -C $(BUILD_WORK)/nghttp2
	+$(MAKE) -C $(BUILD_WORK)/nghttp2 install \
		DESTDIR="$(BUILD_STAGE)/nghttp2"
	$(call AFTER_BUILD,copy)
endif

nghttp2-package: nghttp2-stage
	rm -rf $(BUILD_DIST)/libnghttp2-{14,dev}
	mkdir -p $(BUILD_DIST)/libnghttp2-{14,dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	cp -a $(BUILD_STAGE)/nghttp2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libnghttp2.14.dylib $(BUILD_DIST)/libnghttp2-14/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	cp -a $(BUILD_STAGE)/nghttp2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/!(libnghttp2.14.dylib) $(BUILD_DIST)/libnghttp2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/nghttp2/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include $(BUILD_DIST)/libnghttp2-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	$(call SIGN,libnghttp2-14,general.xml)
	$(call PACK,libnghttp2-14,DEB_NGHTTP2_V)
	$(call PACK,libnghttp2-dev,DEB_NGHTTP2_V)

	rm -rf $(BUILD_DIST)/libnghttp2-{14,dev}

.PHONY: nghttp2 nghttp2-package
