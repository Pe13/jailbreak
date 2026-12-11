ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# pure, a fish prompt (owner's request, 2026-12-11: part of CachyOS's fish setup, whose
# cachyos-fish-config depends on it). Fish scripts only, installed in fish's vendor
# directories, which fish loads by itself (fish port patch 0003). Its container check only
# runs on Linux, and its release check is off by default.
SUBPROJECTS               += fish-pure-prompt
FISH_PURE_PROMPT_VERSION  := 4.19.4
FISH_PURE_PROMPT_SHA256   := fce40e8fef9fc90dfd1cb8e9195453e8c2b4d66cf75e180791946f6b7e9f4711
DEB_FISH_PURE_PROMPT_V    ?= $(FISH_PURE_PROMPT_VERSION)+ios1

fish-pure-prompt-setup: setup
	$(call GITHUB_ARCHIVE,pure-fish,pure,$(FISH_PURE_PROMPT_VERSION),v$(FISH_PURE_PROMPT_VERSION))
	$(call CHECKSUM_VERIFY,sha256,pure-$(FISH_PURE_PROMPT_VERSION).tar.gz,$(FISH_PURE_PROMPT_SHA256))
	$(call EXTRACT_TAR,pure-$(FISH_PURE_PROMPT_VERSION).tar.gz,pure-$(FISH_PURE_PROMPT_VERSION),fish-pure-prompt)

ifneq ($(wildcard $(BUILD_WORK)/fish-pure-prompt/.build_complete),)
fish-pure-prompt:
	@echo "Using previously built fish-pure-prompt."
else
fish-pure-prompt: fish-pure-prompt-setup
	rm -rf $(BUILD_STAGE)/fish-pure-prompt
	mkdir -p $(BUILD_STAGE)/fish-pure-prompt$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_conf.d \
		$(BUILD_STAGE)/fish-pure-prompt$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_functions.d
	cp -a $(BUILD_WORK)/fish-pure-prompt/conf.d/*.fish \
		$(BUILD_STAGE)/fish-pure-prompt$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_conf.d/
	cp -a $(BUILD_WORK)/fish-pure-prompt/functions/*.fish \
		$(BUILD_STAGE)/fish-pure-prompt$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_functions.d/
	touch $(BUILD_WORK)/fish-pure-prompt/.build_complete
endif

fish-pure-prompt-package: fish-pure-prompt-stage
	rm -rf $(BUILD_DIST)/fish-pure-prompt
	mkdir -p $(BUILD_DIST)/fish-pure-prompt
	cp -a $(BUILD_STAGE)/fish-pure-prompt/. $(BUILD_DIST)/fish-pure-prompt/
	$(call PACK,fish-pure-prompt,DEB_FISH_PURE_PROMPT_V)
	rm -rf $(BUILD_DIST)/fish-pure-prompt

.PHONY: fish-pure-prompt fish-pure-prompt-package
