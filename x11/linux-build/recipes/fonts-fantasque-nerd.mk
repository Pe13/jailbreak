ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Fantasque Sans Mono, Nerd Font edition (owner's request, 2026-12-11: CachyOS's fish setup
# depends on it, as ttf-fantasque-nerd). Its glyphs include the file and folder icons eza
# prints (ls, ll, la and lt in the CachyOS config). With it installed, fontconfig gives
# terminals those glyphs even when their main font lacks them.
# Data only: the fonts from the Nerd Fonts release (what Arch packages too), sha256 pinned.
# Patching the fonts here would need fontforge on the build host.
SUBPROJECTS                += fonts-fantasque-nerd
FONTS_FANTASQUE_NERD_VERSION := 3.5.1
FONTS_FANTASQUE_NERD_SHA256  := e7e0d7bd558a4e1cc0b448b8dfc6ae0bb7977683aaab6ddab24761e274d0a3dc
DEB_FONTS_FANTASQUE_NERD_V   ?= $(FONTS_FANTASQUE_NERD_VERSION)+ios1
FONTS_FANTASQUE_NERD_TAR     := FantasqueSansMono-nerd-$(FONTS_FANTASQUE_NERD_VERSION).tar.xz

fonts-fantasque-nerd-setup: setup
	$(call DOWNLOAD_FILE,$(BUILD_SOURCE)/$(FONTS_FANTASQUE_NERD_TAR),https://github.com/ryanoasis/nerd-fonts/releases/download/v$(FONTS_FANTASQUE_NERD_VERSION)/FantasqueSansMono.tar.xz)
	$(call CHECKSUM_VERIFY,sha256,$(FONTS_FANTASQUE_NERD_TAR),$(FONTS_FANTASQUE_NERD_SHA256))
	mkdir -p $(BUILD_WORK)/fonts-fantasque-nerd
	tar -xf $(BUILD_SOURCE)/$(FONTS_FANTASQUE_NERD_TAR) -C $(BUILD_WORK)/fonts-fantasque-nerd
	# PACK ships a work tree's LICENSE as the package's licence.
	cp $(BUILD_WORK)/fonts-fantasque-nerd/OFL.txt $(BUILD_WORK)/fonts-fantasque-nerd/LICENSE

ifneq ($(wildcard $(BUILD_WORK)/fonts-fantasque-nerd/.build_complete),)
fonts-fantasque-nerd:
	@echo "Using previously built fonts-fantasque-nerd."
else
fonts-fantasque-nerd: fonts-fantasque-nerd-setup
	rm -rf $(BUILD_STAGE)/fonts-fantasque-nerd
	mkdir -p $(BUILD_STAGE)/fonts-fantasque-nerd$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fonts/truetype/fantasque-nerd
	install -m 0644 $(BUILD_WORK)/fonts-fantasque-nerd/*.ttf \
		$(BUILD_STAGE)/fonts-fantasque-nerd$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fonts/truetype/fantasque-nerd/
	touch $(BUILD_WORK)/fonts-fantasque-nerd/.build_complete
endif

fonts-fantasque-nerd-package: fonts-fantasque-nerd-stage
	rm -rf $(BUILD_DIST)/fonts-fantasque-nerd
	mkdir -p $(BUILD_DIST)/fonts-fantasque-nerd
	cp -a $(BUILD_STAGE)/fonts-fantasque-nerd/. $(BUILD_DIST)/fonts-fantasque-nerd/
	$(call PACK,fonts-fantasque-nerd,DEB_FONTS_FANTASQUE_NERD_V)
	rm -rf $(BUILD_DIST)/fonts-fantasque-nerd

.PHONY: fonts-fantasque-nerd fonts-fantasque-nerd-package
