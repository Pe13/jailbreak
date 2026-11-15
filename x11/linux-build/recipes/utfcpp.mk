ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS   += utfcpp
UTFCPP_VERSION := 4.0.8
DEB_UTFCPP_V   ?= $(UTFCPP_VERSION)+ios1

utfcpp-setup: setup
	$(call GITHUB_ARCHIVE,nemtrif,utfcpp,$(UTFCPP_VERSION),v$(UTFCPP_VERSION))
	$(call EXTRACT_TAR,utfcpp-$(UTFCPP_VERSION).tar.gz,utfcpp-$(UTFCPP_VERSION),utfcpp)
	mkdir -p $(BUILD_WORK)/utfcpp/build

ifneq ($(wildcard $(BUILD_WORK)/utfcpp/.build_complete),)
utfcpp:
	@echo "Using previously built utfcpp."
else
utfcpp: utfcpp-setup
	cd $(BUILD_WORK)/utfcpp/build && cmake . \
		$(DEFAULT_CMAKE_FLAGS) \
		..
	+$(MAKE) -C $(BUILD_WORK)/utfcpp/build
	+$(MAKE) -C $(BUILD_WORK)/utfcpp/build install \
		DESTDIR="$(BUILD_STAGE)/utfcpp"
	$(call AFTER_BUILD,copy)
endif

utfcpp-package: utfcpp-stage
	# utfcpp.mk Package Structure
	rm -rf $(BUILD_DIST)/libutfcpp-dev
	mkdir -p $(BUILD_DIST)/libutfcpp-dev

	# utfcpp.mk Prep libutfcpp-dev
	cp -a $(BUILD_STAGE)/utfcpp/. $(BUILD_DIST)/libutfcpp-dev
	rm -f $(BUILD_DIST)/libutfcpp-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/*.la
	rm -rf $(BUILD_DIST)/libutfcpp-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3*

	# utfcpp.mk Sign

	# utfcpp.mk Make .debs
	$(call PACK,libutfcpp-dev,DEB_UTFCPP_V)

	# utfcpp.mk Build cleanup
	rm -rf $(BUILD_DIST)/libutfcpp-dev

.PHONY: utfcpp utfcpp-package
