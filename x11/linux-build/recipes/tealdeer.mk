ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# tealdeer, a fast tldr client: `tldr <command>` shows short examples (owner's request,
# 2026-12-11: part of CachyOS's fish setup). Built with cargo, as eza is, with its default
# features (rustls, with the bundled WebPKI roots and the system's, read through
# Security.framework). The pages are not shipped: `tldr --update` downloads them into
# the user's cache, as upstream does. Port patch 0001 makes iOS use the macOS pages
# (upstream's fallback for unlisted systems does not compile).
#
# Source: GitHub's tag archive (sha256 pinned). Setup runs `cargo vendor` against the shipped
# Cargo.lock, with CARGO_HOME inside the work tree.

SUBPROJECTS       += tealdeer
TEALDEER_VERSION  := 1.9.1
TEALDEER_SHA256   := 78e7dbfcc2c8975c143a9746b073a3af875cdee72819bc383fbd411bae2c553c
DEB_TEALDEER_V    ?= $(TEALDEER_VERSION)+ios1
TEALDEER_BIN      := $(BUILD_WORK)/tealdeer/.bin
TEALDEER_RUSTFLAGS := -Clink-arg=-B$(TEALDEER_BIN)/ -Clink-arg=-isysroot -Clink-arg=$(TARGET_SYSROOT) -Clink-arg=-miphoneos-version-min=16.0 -Clink-arg=$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libiosexec.1.tbd

# CARGO_TARGET_DIR stays in the work tree (on /home): never on the /tmp tmpfs.
TEALDEER_ENV := \
	PATH="$(BUILD_TOOLS):$$PATH" \
	CARGO_HOME="$(BUILD_WORK)/tealdeer/.cargo-home" \
	CARGO_TARGET_DIR="$(BUILD_WORK)/tealdeer/target" \
	CARGO_TARGET_AARCH64_APPLE_IOS_LINKER="$(GNU_HOST_TRIPLE)-clang" \
	CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="$(TEALDEER_RUSTFLAGS)" \
	CC_aarch64_apple_ios="$(CC)" \
	CFLAGS_aarch64_apple_ios="$(CFLAGS)" \
	AR_aarch64_apple_ios="$(GNU_HOST_TRIPLE)-ar" \
	IPHONEOS_DEPLOYMENT_TARGET=16.0 \
	RUSTUP_TOOLCHAIN=stable

tealdeer-setup: setup
	$(call GITHUB_ARCHIVE,tealdeer-rs,tealdeer,$(TEALDEER_VERSION),v$(TEALDEER_VERSION))
	$(call CHECKSUM_VERIFY,sha256,tealdeer-$(TEALDEER_VERSION).tar.gz,$(TEALDEER_SHA256))
	$(call EXTRACT_TAR,tealdeer-$(TEALDEER_VERSION).tar.gz,tealdeer-$(TEALDEER_VERSION),tealdeer)
	mkdir -p $(BUILD_WORK)/tealdeer/.cargo
	if [ ! -d $(BUILD_WORK)/tealdeer/vendor ]; then \
		cd $(BUILD_WORK)/tealdeer && CARGO_HOME="$(BUILD_WORK)/tealdeer/.cargo-home" \
			cargo vendor --locked vendor > $(BUILD_WORK)/tealdeer/.cargo/config.toml; \
	fi
	$(call DO_PATCH,tealdeer,tealdeer,-p1)
	# clang must find cctools' ld64 when cargo links for iOS.
	mkdir -p $(TEALDEER_BIN)
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(TEALDEER_BIN)/ld

ifneq ($(wildcard $(BUILD_WORK)/tealdeer/.build_complete),)
tealdeer:
	@echo "Using previously built tealdeer."
else
tealdeer: tealdeer-setup libiosexec
	cd $(BUILD_WORK)/tealdeer && $(TEALDEER_ENV) cargo build --release --offline --locked \
		--target aarch64-apple-ios
	rm -rf $(BUILD_STAGE)/tealdeer
	install -Dm 0755 $(BUILD_WORK)/tealdeer/target/aarch64-apple-ios/release/tldr \
		$(BUILD_STAGE)/tealdeer$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/tldr
	install -Dm 0644 $(BUILD_WORK)/tealdeer/completion/fish_tealdeer \
		$(BUILD_STAGE)/tealdeer$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_completions.d/tldr.fish
	install -Dm 0644 $(BUILD_WORK)/tealdeer/completion/bash_tealdeer \
		$(BUILD_STAGE)/tealdeer$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/bash-completion/completions/tldr
	install -Dm 0644 $(BUILD_WORK)/tealdeer/completion/zsh_tealdeer \
		$(BUILD_STAGE)/tealdeer$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/site-functions/_tldr
	# Adds the $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib rpath and strips.
	$(call AFTER_BUILD)
endif

tealdeer-package: tealdeer-stage
	rm -rf $(BUILD_DIST)/tealdeer
	mkdir -p $(BUILD_DIST)/tealdeer
	cp -a $(BUILD_STAGE)/tealdeer/. $(BUILD_DIST)/tealdeer/
	$(call SIGN,tealdeer,general.xml)
	$(call PACK,tealdeer,DEB_TEALDEER_V)
	rm -rf $(BUILD_DIST)/tealdeer

.PHONY: tealdeer tealdeer-package
