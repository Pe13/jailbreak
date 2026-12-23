ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Alacritty, the OpenGL terminal emulator (Rust: winit + glutin), as a Wayland client of
# iosc or of a compositor nested in it (niri, KWin). It draws through ANGLE behind the
# iosc EGL shim (GLES 3 context, alacritty's GLES 2 renderer). Built
# --no-default-features --features wayland: no X11.
#
# Port patches: 0001 adds the `xios_wayland` cfg (set in the RUSTFLAGS below), which makes
# winit, glutin and copypasta treat iOS as a Wayland/EGL platform instead of UIKit, and
# gives the dlopen loaders Darwin library names; 0002 adds Darwin branches to the vendored
# Wayland client crates; 0003 fixes alacritty's own iOS paths (IUTF8, cwd, libiosexec).
#
# Sources: the GitHub tag archive (sha256 as fetched 2026-12-11) and its crates, vendored by
# `cargo vendor` at setup (network; every crate is checked against Cargo.lock's sha256).
# 0001 and 0002 edit vendored crates; cargo refuses an edited crate whose
# .cargo-checksum.json lists files, so setup empties that list for exactly those crates.
#
# The binary dlopens libwayland-client/-cursor/-egl, libxkbcommon and libEGL by leaf name,
# which dyld looks up through LC_RPATH: ANGLE's directory (the iosc EGL shim) comes first,
# then the usual library directory (AFTER_BUILD adds it).

SUBPROJECTS           += alacritty
ALACRITTY_VERSION     := 0.17.0
ALACRITTY_SHA256      := 38d6527d346cda5c6049332a1f3338a89ea66cd7981b54d4c3ce801b392496f8
DEB_ALACRITTY_V       ?= $(ALACRITTY_VERSION)+ios2
ALACRITTY_BIN         := $(BUILD_WORK)/alacritty/.bin
ALACRITTY_PATCHED_CRATES := winit glutin glutin_egl_sys copypasta wayland-sys xkbcommon-dl \
	wayland-backend calloop smithay-client-toolkit wayland-cursor
ALACRITTY_RUSTFLAGS   := --cfg xios_wayland -Clink-arg=-B$(ALACRITTY_BIN)/ \
	-Clink-arg=-isysroot -Clink-arg=$(TARGET_SYSROOT) -Clink-arg=-miphoneos-version-min=16.0 \
	-L$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
	-Clink-arg=-rpath -Clink-arg=$(MEMO_PREFIX)/lib/angle

# CARGO_TARGET_DIR stays in the work tree (on /home): never on the /tmp tmpfs.
ALACRITTY_ENV := \
	PATH="$(BUILD_TOOLS):$$PATH" \
	PKG_CONFIG="$(BUILD_TOOLS)/cross-pkg-config" \
	PKG_CONFIG_ALLOW_CROSS=1 \
	CARGO_TARGET_DIR="$(BUILD_WORK)/alacritty/target" \
	CARGO_TARGET_AARCH64_APPLE_IOS_LINKER="$(GNU_HOST_TRIPLE)-clang" \
	CARGO_TARGET_AARCH64_APPLE_IOS_RUSTFLAGS="$(ALACRITTY_RUSTFLAGS)" \
	CC_aarch64_apple_ios="$(CC)" \
	CFLAGS_aarch64_apple_ios="$(CFLAGS)" \
	AR_aarch64_apple_ios="$(GNU_HOST_TRIPLE)-ar" \
	IPHONEOS_DEPLOYMENT_TARGET=16.0

alacritty-setup: setup
	$(call GITHUB_ARCHIVE,alacritty,alacritty,$(ALACRITTY_VERSION),v$(ALACRITTY_VERSION))
	$(call CHECKSUM_VERIFY,sha256,alacritty-$(ALACRITTY_VERSION).tar.gz,$(ALACRITTY_SHA256))
	$(call EXTRACT_TAR,alacritty-$(ALACRITTY_VERSION).tar.gz,alacritty-$(ALACRITTY_VERSION),alacritty)
	if [ ! -d $(BUILD_WORK)/alacritty/vendor ]; then \
		cd $(BUILD_WORK)/alacritty && cargo vendor --locked vendor > /dev/null; \
	fi
	$(call DO_PATCH,alacritty,alacritty,-p1)
	for crate in $(ALACRITTY_PATCHED_CRATES); do \
		sed -i 's/"files":{[^}]*}/"files":{}/' $(BUILD_WORK)/alacritty/vendor/$$crate/.cargo-checksum.json || exit 1; \
	done
	mkdir -p $(BUILD_WORK)/alacritty/.cargo
	printf '%s\n' \
		'[source.crates-io]' \
		'replace-with = "vendored-sources"' \
		'' \
		'[source.vendored-sources]' \
		'directory = "vendor"' > $(BUILD_WORK)/alacritty/.cargo/config.toml
	# clang must find cctools' ld64 when cargo links for iOS.
	mkdir -p $(ALACRITTY_BIN)
	ln -sf $$(command -v $(GNU_HOST_TRIPLE)-ld) $(ALACRITTY_BIN)/ld

ifneq ($(wildcard $(BUILD_WORK)/alacritty/.build_complete),)
alacritty:
	@echo "Using previously built alacritty."
else
alacritty: alacritty-setup xios-egl-shim freetype fontconfig libiosexec wayland libxkbcommon
	cd $(BUILD_WORK)/alacritty && $(ALACRITTY_ENV) cargo build --release --offline --locked \
		--target aarch64-apple-ios -p alacritty \
		--no-default-features --features wayland
	rm -rf $(BUILD_STAGE)/alacritty
	mkdir -p $(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp -a $(BUILD_WORK)/alacritty/target/aarch64-apple-ios/release/alacritty \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/alacritty
	# Desktop entry, icon and shell completions, as upstream's INSTALL.md places them. The
	# terminfo entry comes from ncurses-term.
	install -Dm 0644 $(BUILD_WORK)/alacritty/extra/linux/Alacritty.desktop \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/Alacritty.desktop
	install -Dm 0644 $(BUILD_WORK)/alacritty/extra/linux/org.alacritty.Alacritty.appdata.xml \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/metainfo/org.alacritty.Alacritty.appdata.xml
	install -Dm 0644 $(BUILD_WORK)/alacritty/extra/logo/alacritty-term.svg \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/pixmaps/Alacritty.svg
	install -Dm 0644 $(BUILD_WORK)/alacritty/extra/completions/_alacritty \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/site-functions/_alacritty
	install -Dm 0644 $(BUILD_WORK)/alacritty/extra/completions/alacritty.bash \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/bash-completion/completions/alacritty
	install -Dm 0644 $(BUILD_WORK)/alacritty/extra/completions/alacritty.fish \
		$(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/fish/vendor_completions.d/alacritty.fish
	# Man pages from their scdoc sources (host scdoc).
	for page in $(BUILD_WORK)/alacritty/extra/man/*.scd; do \
		name=$$(basename $$page .scd); section=$${name##*.}; \
		mkdir -p $(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man$$section; \
		scdoc < $$page > $(BUILD_STAGE)/alacritty$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man$$section/$$name || exit 1; \
	done
	# Adds the $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib rpath and strips.
	$(call AFTER_BUILD)
endif

alacritty-package: alacritty-stage
	rm -rf $(BUILD_DIST)/alacritty
	mkdir -p $(BUILD_DIST)/alacritty
	cp -a $(BUILD_STAGE)/alacritty/. $(BUILD_DIST)/alacritty/
	# alacritty creates its own EGL display (through the iosc shim): GPU client entitlements.
	$(call SIGN,alacritty,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,alacritty,DEB_ALACRITTY_V)
	rm -rf $(BUILD_DIST)/alacritty

.PHONY: alacritty alacritty-package
