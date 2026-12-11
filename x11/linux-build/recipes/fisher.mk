ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# fisher, the fish plugin manager (owner's request, 2026-12-11: part of CachyOS's fish
# setup). Fish scripts only, installed in fish's vendor directories (fish port patch 0003).
# Plugins it installs go in the user's ~/.config/fish; downloading them needs curl.
SUBPROJECTS     += fisher
FISHER_VERSION  := 4.4.8
FISHER_SHA256   := 6e1b9cdc8a49918b817f87e15bebf5e8af749f856fb10808cdb9a889f77f1eae
DEB_FISHER_V    ?= $(FISHER_VERSION)+ios1

fisher-setup: setup
	$(call GITHUB_ARCHIVE,jorgebucaran,fisher,$(FISHER_VERSION),$(FISHER_VERSION))
	$(call CHECKSUM_VERIFY,sha256,fisher-$(FISHER_VERSION).tar.gz,$(FISHER_SHA256))
	$(call EXTRACT_TAR,fisher-$(FISHER_VERSION).tar.gz,fisher-$(FISHER_VERSION),fisher)

ifneq ($(wildcard $(BUILD_WORK)/fisher/.build_complete),)
fisher:
	@echo "Using previously built fisher."
else
fisher: fisher-setup
	rm -rf $(BUILD_STAGE)/fisher
	install -Dm 0644 $(BUILD_WORK)/fisher/functions/fisher.fish \
		$(BUILD_STAGE)/fisher$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_functions.d/fisher.fish
	install -Dm 0644 $(BUILD_WORK)/fisher/completions/fisher.fish \
		$(BUILD_STAGE)/fisher$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_completions.d/fisher.fish
	touch $(BUILD_WORK)/fisher/.build_complete
endif

fisher-package: fisher-stage
	rm -rf $(BUILD_DIST)/fisher
	mkdir -p $(BUILD_DIST)/fisher
	cp -a $(BUILD_STAGE)/fisher/. $(BUILD_DIST)/fisher/
	$(call PACK,fisher,DEB_FISHER_V)
	rm -rf $(BUILD_DIST)/fisher

.PHONY: fisher fisher-package
