ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Ladybird, upstream release branch 2026.48 of 2026-11-25, with its Qt UI as a Wayland client of the Xios desktop.
#
# APPLE and IOS are both true in its CMake. The engine patches (x11/ports/ladybird) make the engine
# take its Darwin paths (Mach IPC, IOSurface) without the macOS frameworks, and the UI build as a
# Linux-style Qt program. Lagom libraries are static, so each helper in libexec is self-contained.
# llvm-ar because cctools ar cannot read response files.
SUBPROJECTS      += ladybird
LADYBIRD_COMMIT  := 492ad9f11cd1a53c61cfb76aac9104a37843c5f3
LADYBIRD_VERSION := 0.1.0~git20261125.492ad9f1
DEB_LADYBIRD_V   ?= $(LADYBIRD_VERSION)+ios10

# The PDF viewer: the version and patch of upstream's vcpkg port (Meta/CMake/vcpkg/overlay-ports/pdfjs), laid out as it does.
# It is JavaScript, with nothing to compile.
LADYBIRD_PDFJS_V      := 6.5.438
LADYBIRD_PDFJS_SHA512 := 708da0d1e90058bfb974991c39fa46dbd81fa1882003d05964071be753866dc2502ff21c135170b42a915ad4704f9969863f2d0ce78f55658adc4a67b776779e
LADYBIRD_PDFJS_DIR    = $(BUILD_WORK)/ladybird/xios-pdfjs

# Optimised for the M1 (the code needs an A14 or newer; use apple-a10 for older iPads). C++ is link-time optimised (ThinLTO),
# linked by ld64 with libLTO (x11/tools/install-cctools-lto.sh), which also honours WebContent's -stack_size (patch 0010;
# ld64.lld accepts it but writes 0). LAGOM_USE_LINKER=SYSTEM: left empty, Lagom picks lld itself (use_linker.cmake). Rust gets one codegen unit but no LTO: that puts a copy of std in every staticlib.
LADYBIRD_CPU   ?= apple-m1
LADYBIRD_CARGO  = $(MEMO_DEPLOYMENT) CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 RUSTFLAGS="-Ctarget-cpu=$(LADYBIRD_CPU)"

ladybird-setup: setup
	@$(GNU_HOST_TRIPLE)-ld -v 2>&1 | grep -q 'LTO support' || { echo "$(GNU_HOST_TRIPLE)-ld has no LTO support: run x11/tools/install-cctools-lto.sh"; exit 1; }
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)
	# A git tree, because the build reads its own HEAD.
	if [ ! -d $(BUILD_WORK)/ladybird/.git ]; then \
		mkdir -p $(BUILD_WORK)/ladybird && \
		git -C $(BUILD_WORK)/ladybird init -q && \
		git -C $(BUILD_WORK)/ladybird fetch -q --depth 1 https://github.com/LadybirdBrowser/ladybird $(LADYBIRD_COMMIT) && \
		git -C $(BUILD_WORK)/ladybird -c advice.detachedHead=false checkout -q FETCH_HEAD; \
	fi
	$(call DO_PATCH,ladybird,ladybird,-p1)
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/mozilla/pdf.js/releases/download/v$(LADYBIRD_PDFJS_V)/pdfjs-$(LADYBIRD_PDFJS_V)-dist.zip)
	echo "$(LADYBIRD_PDFJS_SHA512)  $(BUILD_SOURCE)/pdfjs-$(LADYBIRD_PDFJS_V)-dist.zip" | sha512sum -c -
	if [ ! -f $(LADYBIRD_PDFJS_DIR)/build/pdf.mjs ]; then \
		rm -rf $(LADYBIRD_PDFJS_DIR) && mkdir -p $(LADYBIRD_PDFJS_DIR) && \
		unzip -q $(BUILD_SOURCE)/pdfjs-$(LADYBIRD_PDFJS_V)-dist.zip -d $(LADYBIRD_PDFJS_DIR) && \
		patch -s -d $(LADYBIRD_PDFJS_DIR) -p1 < $(BUILD_WORK)/ladybird/Meta/CMake/vcpkg/overlay-ports/pdfjs/0001-ladybird-embed.patch && \
		printf '%s\n' '{"en-us":"en-US/viewer.ftl"}' > $(LADYBIRD_PDFJS_DIR)/web/locale/locale.json; \
	fi

ifneq ($(wildcard $(BUILD_WORK)/ladybird/.build_complete),)
ladybird:
	@echo "Using previously built ladybird."
else
ladybird: ladybird-setup skia qtbase qtpositioning qtwayland brotli curl fast-float ffmpeg fontconfig freetype harfbuzz icu4c libjpeg-turbo libpng16 libpsl libwebp llvm-libc mimalloc openssl pulseaudio sdl3 simdjson simdutf sqlite3 woff2 wuffs zlib zmij
	mkdir -p $(BUILD_WORK)/ladybird/build
	if [ ! -f $(BUILD_WORK)/ladybird/build/build.ninja ]; then \
		cd $(BUILD_WORK)/ladybird/build && cmake .. \
			-G Ninja \
			$(QT6_MODULE_CMAKE_FLAGS) \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_CXX_FLAGS="$(CXXFLAGS) -include $(QT6_IOSEXEC_FIXUP_H) -D__IOS__ -mcpu=$(LADYBIRD_CPU)" \
			-DCMAKE_OBJCXX_FLAGS="$(CXXFLAGS) -include $(QT6_IOSEXEC_FIXUP_H) -D__IOS__ -mcpu=$(LADYBIRD_CPU)" \
			-DCMAKE_AR=/usr/bin/llvm-ar \
			-DCMAKE_RANLIB=/usr/bin/llvm-ranlib \
			-DLAGOM_USE_LINKER=SYSTEM \
			-DIOS=ON \
			-DBUILD_SHARED_LIBS=OFF \
			-DCMAKE_INSTALL_LIBEXECDIR=libexec/ladybird \
			-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
			-DCMAKE_INSTALL_RPATH=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
			-DLADYBIRD_ANGLE_DIR=$(BUILD_BASE)$(MEMO_PREFIX)/lib/angle \
			-DBROTLI_EXECUTABLE=/usr/bin/brotli \
			-DPDFJS_DIR=$(LADYBIRD_PDFJS_DIR) \
			-DRUST_TARGET_TRIPLE=$(RUST_TARGET) \
			-DENABLE_GUI_TARGETS=ON \
			-DENABLE_INSTALL_HEADERS=OFF \
			-DENABLE_INSTALL_FREEDESKTOP_FILES=ON \
			-DLADYBIRD_ENABLE_LTO=ON \
			-DENABLE_LAGOM_CCACHE=OFF \
			-DBUILD_TESTING=OFF \
			-DVCPKG_ROOT=; \
	fi
	+$(LADYBIRD_CARGO) ninja -C $(BUILD_WORK)/ladybird/build ladybird
	+DESTDIR="$(BUILD_STAGE)/ladybird" cmake --install $(BUILD_WORK)/ladybird/build --component ladybird_Runtime
	+DESTDIR="$(BUILD_STAGE)/ladybird" cmake --install $(BUILD_WORK)/ladybird/build --component ladybird_Freedesktop
	$(call AFTER_BUILD)
endif

ladybird-package: ladybird-stage
	# ladybird.mk Package Structure
	rm -rf $(BUILD_DIST)/ladybird
	mkdir -p $(BUILD_DIST)/ladybird
	cp -a $(BUILD_STAGE)/ladybird/. $(BUILD_DIST)/ladybird

	# ladybird.mk Wrapper. The real binary stays in bin/ (it finds ../libexec/ladybird and ../share/Lagom from its own
	# path); bin/Ladybird sets what a Qt Wayland client needs here, as bin/mixxx does. ANGLE comes after the
	# system libraries; the Compositor links it by path.
	mv $(BUILD_DIST)/ladybird/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Ladybird $(BUILD_DIST)/ladybird/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Ladybird.real
	printf '%s\n' \
		'#!/bin/sh' \
		'export QT_QPA_PLATFORM="$${QT_QPA_PLATFORM:-wayland}"' \
		'export QT_WAYLAND_CLIENT_BUFFER_INTEGRATION="$${QT_WAYLAND_CLIENT_BUFFER_INTEGRATION:-wayland-egl}"' \
		'export QSG_RHI_BACKEND="$${QSG_RHI_BACKEND:-opengl}"' \
		'export QT_PLUGIN_PATH="$${QT_PLUGIN_PATH:-$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/qt6/plugins}"' \
		'export DYLD_LIBRARY_PATH="$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib:$(MEMO_PREFIX)/lib/angle$${DYLD_LIBRARY_PATH:+:$$DYLD_LIBRARY_PATH}"' \
		'export PULSE_SERVER="$${PULSE_SERVER:-unix:$(MEMO_PREFIX)/tmp/pulse/native}"' \
		'ulimit -n 10240 2>/dev/null || true' \
		'exec $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Ladybird.real "$$@"' \
		> $(BUILD_DIST)/ladybird/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Ladybird
	chmod 0755 $(BUILD_DIST)/ladybird/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/Ladybird
	# Upstream's entry starts every launch on a throwaway profile (--force-new-process).
	sed -i 's|^Exec=Ladybird --force-new-process|Exec=Ladybird|' \
		$(BUILD_DIST)/ladybird/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/applications/org.ladybird.Ladybird.desktop \
		$(BUILD_DIST)/ladybird/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/dbus-1/services/org.ladybird.Ladybird.service

	# ladybird.mk Sign (GPU client entitlements for every process: IOSurface buffers, ANGLE in the Compositor; plus VideoToolbox VP9)
	$(call SIGN,ladybird,ladybird-ent.xml,,,nogeneral)

	# ladybird.mk Make .debs
	$(call PACK,ladybird,DEB_LADYBIRD_V)

	# ladybird.mk Build cleanup
	rm -rf $(BUILD_DIST)/ladybird

.PHONY: ladybird ladybird-package
