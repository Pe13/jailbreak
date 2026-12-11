ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# autopair.fish: auto-closes brackets and quotes in fish (owner's request, 2026-12-11: part
# of CachyOS's fish setup). Fish scripts only, installed in fish's vendor directories
# (fish port patch 0003 makes fish load them).
SUBPROJECTS            += fish-autopair
FISH_AUTOPAIR_VERSION  := 1.0.4
FISH_AUTOPAIR_SHA256   := ba2686d0d3b738f6f08654f4f4c3dc50e556c9a0605bcde08bf93431d737ac85
DEB_FISH_AUTOPAIR_V    ?= $(FISH_AUTOPAIR_VERSION)+ios1

fish-autopair-setup: setup
	$(call GITHUB_ARCHIVE,jorgebucaran,autopair.fish,$(FISH_AUTOPAIR_VERSION),$(FISH_AUTOPAIR_VERSION))
	$(call CHECKSUM_VERIFY,sha256,autopair.fish-$(FISH_AUTOPAIR_VERSION).tar.gz,$(FISH_AUTOPAIR_SHA256))
	$(call EXTRACT_TAR,autopair.fish-$(FISH_AUTOPAIR_VERSION).tar.gz,autopair.fish-$(FISH_AUTOPAIR_VERSION),fish-autopair)

ifneq ($(wildcard $(BUILD_WORK)/fish-autopair/.build_complete),)
fish-autopair:
	@echo "Using previously built fish-autopair."
else
fish-autopair: fish-autopair-setup
	rm -rf $(BUILD_STAGE)/fish-autopair
	mkdir -p $(BUILD_STAGE)/fish-autopair$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_conf.d \
		$(BUILD_STAGE)/fish-autopair$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_functions.d
	cp -a $(BUILD_WORK)/fish-autopair/conf.d/*.fish \
		$(BUILD_STAGE)/fish-autopair$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_conf.d/
	cp -a $(BUILD_WORK)/fish-autopair/functions/*.fish \
		$(BUILD_STAGE)/fish-autopair$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_functions.d/
	touch $(BUILD_WORK)/fish-autopair/.build_complete
endif

fish-autopair-package: fish-autopair-stage
	rm -rf $(BUILD_DIST)/fish-autopair
	mkdir -p $(BUILD_DIST)/fish-autopair
	cp -a $(BUILD_STAGE)/fish-autopair/. $(BUILD_DIST)/fish-autopair/
	$(call PACK,fish-autopair,DEB_FISH_AUTOPAIR_V)
	rm -rf $(BUILD_DIST)/fish-autopair

.PHONY: fish-autopair fish-autopair-package
