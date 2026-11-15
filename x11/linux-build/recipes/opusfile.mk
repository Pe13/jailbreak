ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += opusfile
OPUSFILE_VERSION := 0.12
DEB_OPUSFILE_V   ?= $(OPUSFILE_VERSION)+ios1

opusfile-setup: setup
	$(call GITHUB_ARCHIVE,xiph,opusfile,$(OPUSFILE_VERSION),refs/tags/v$(OPUSFILE_VERSION))
	$(call EXTRACT_TAR,opusfile-$(OPUSFILE_VERSION).tar.gz,opusfile-$(OPUSFILE_VERSION),opusfile)

ifneq ($(wildcard $(BUILD_WORK)/opusfile/.build_complete),)
opusfile:
	@echo "Using previously built opusfile."
else
opusfile: opusfile-setup openssl
	cd $(BUILD_WORK)/opusfile && autoreconf -fi && \
		./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS)
	+$(MAKE) -C $(BUILD_WORK)/opusfile
	+$(MAKE) -C $(BUILD_WORK)/opusfile install \
		DESTDIR=$(BUILD_STAGE)/opusfile
	$(call AFTER_BUILD,copy)
endif

opusfile-package: opusfile-stage
	# opusfile.mk Package Structure
	rm -rf $(BUILD_DIST)/libopusfile0 $(BUILD_DIST)/libopusfile-dev
	mkdir -p $(BUILD_DIST)/libopusfile0 $(BUILD_DIST)/libopusfile-dev

	# opusfile.mk Prep libopusfile-dev
	cp -a $(BUILD_STAGE)/opusfile/. $(BUILD_DIST)/libopusfile-dev

	# opusfile.mk Prep libopusfile0
	mkdir -p $(BUILD_DIST)/libopusfile0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	mv $(BUILD_DIST)/libopusfile-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libopusfile.[0-9]*.dylib $(BUILD_DIST)/libopusfile0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	mv $(BUILD_DIST)/libopusfile-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libopusurl.[0-9]*.dylib $(BUILD_DIST)/libopusfile0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	rm -f $(BUILD_DIST)/libopusfile-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libopusfile-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# opusfile.mk Sign
	$(call SIGN,libopusfile0,general.xml)

	# opusfile.mk Make .debs
	$(call PACK,libopusfile0,DEB_OPUSFILE_V)
	$(call PACK,libopusfile-dev,DEB_OPUSFILE_V)

	# opusfile.mk Build cleanup
	rm -rf $(BUILD_DIST)/libopusfile0 $(BUILD_DIST)/libopusfile-dev

.PHONY: opusfile opusfile-package
