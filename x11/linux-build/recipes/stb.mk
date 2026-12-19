ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# stb single-file libraries, installed as headers under include/stb/ with an stb.pc, the
# Debian libstb-dev layout. Needed by noctalia (ROADMAP R29), which wants
# stb/stb_image_resize2.h and stb/stb_image_write.h. Upstream has no releases: pinned to a
# master commit, archive sha256 fetched 2026-12-08. At this commit upstream keeps
# stb_image_resize2.h under deprecated/ (still the current resizer API); it is installed
# beside the others.

SUBPROJECTS    += stb
STB_COMMIT     := 6b5799bae8a1fe3792691ef4b72ae26434c3e799
STB_DATE       := 20261119
STB_SHA256     := 87e9ecd2d2e0cb8fa35bf5a93ea6ca3999595ea4f0a4738ed1aac0a34cbd4da9
DEB_STB_V      ?= 0.0~git$(STB_DATE)+ios1

stb-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/stb-$(STB_COMMIT).tar.gz,https://github.com/nothings/stb/archive/$(STB_COMMIT).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,stb-$(STB_COMMIT).tar.gz,$(STB_SHA256))
	$(call EXTRACT_TAR,stb-$(STB_COMMIT).tar.gz,stb-$(STB_COMMIT),stb)

ifneq ($(wildcard $(BUILD_WORK)/stb/.build_complete),)
stb:
	@echo "Using previously built stb."
else
stb: stb-setup
	mkdir -p $(BUILD_STAGE)/stb/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/stb \
		$(BUILD_STAGE)/stb/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig
	cp -a $(BUILD_WORK)/stb/*.h $(BUILD_WORK)/stb/stb_vorbis.c \
		$(BUILD_WORK)/stb/deprecated/stb_image_resize2.h \
		$(BUILD_STAGE)/stb/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/stb/
	echo -e "prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)\n\
	includedir=\$${prefix}/include/stb\n\
	\n\
	Name: stb\n\
	Description: single-file public domain libraries for C/C++\n\
	Version: $(DEB_STB_V)\n\
	Cflags: -I\$${includedir}" | sed 's/^[[:space:]]*//' > $(BUILD_STAGE)/stb/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/stb.pc
	$(call AFTER_BUILD,copy)
endif

stb-package: stb-stage
	rm -rf $(BUILD_DIST)/libstb-dev
	mkdir -p $(BUILD_DIST)/libstb-dev
	cp -a $(BUILD_STAGE)/stb/. $(BUILD_DIST)/libstb-dev
	# Headers only: nothing to sign.
	$(call PACK,libstb-dev,DEB_STB_V)
	rm -rf $(BUILD_DIST)/libstb-dev

.PHONY: stb stb-package
