ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Ladybird, upstream master of 2026-09-30, with its Qt UI as a Wayland client of the Xios desktop.
#
# APPLE and IOS are both true in its CMake. The engine patches (x11/ports/ladybird) make the engine
# take its Darwin paths (Mach IPC, IOSurface) without the macOS frameworks, and the UI build as a
# Linux-style Qt program. Lagom libraries are static, so each helper in libexec is self-contained.
# llvm-ar because cctools ar cannot read response files.
# The build needs two host programs of its own (flapc, generate-libjs-bytecode), built first.
SUBPROJECTS      += ladybird
LADYBIRD_COMMIT  := b9c913c09f6dc8031749dd1d3f44417225077a84
LADYBIRD_VERSION := 0.1.0~git20260930.b9c913c0
DEB_LADYBIRD_V   ?= $(LADYBIRD_VERSION)+ios7

# The PDF viewer: the version and patch of upstream's vcpkg port (Meta/CMake/vcpkg/overlay-ports/pdfjs), laid out as it does.
# It is JavaScript, with nothing to compile.
LADYBIRD_PDFJS_V      := 5.6.205
LADYBIRD_PDFJS_SHA512 := 66fecdb8a80d013b592c361e85abd7eeea5bc35f0131b771cc25a1878d7737704458dc715670aace3c7d3437f85388dff04796fe117eef01be81fd0d192f73a2
LADYBIRD_PDFJS_DIR    = $(BUILD_WORK)/ladybird/xios-pdfjs

# Optimised for the M1 (the code needs an A14 or newer; use apple-a10 for older iPads). C++ is link-time optimised, which
# needs lld: cctools ld has no LTO. Rust gets one codegen unit but no LTO: that puts a copy of std in every staticlib.
LADYBIRD_CPU   ?= apple-m1
LADYBIRD_CARGO  = CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 RUSTFLAGS="-Ctarget-cpu=$(LADYBIRD_CPU)"

LADYBIRD_HOST_BIN = $(BUILD_WORK)/ladybird/xios-host-bin

ladybird-setup: setup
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
ladybird: ladybird-setup skia qtbase qtpositioning qtwayland brotli curl fast-float ffmpeg fontconfig freetype harfbuzz icu4c libfmt libjpeg-turbo libpng16 libpsl libtommath libwebp libxml2 mimalloc openssl pulseaudio sdl3 simdjson simdutf sqlite3 woff2 wuffs zlib
	mkdir -p $(LADYBIRD_HOST_BIN) $(BUILD_WORK)/ladybird/build
	# Host programs. env -i: make exports the target's compiler flags, which cargo's build scripts would use.
	if [ ! -x $(LADYBIRD_HOST_BIN)/generate-libjs-bytecode ]; then \
		cd $(BUILD_WORK)/ladybird/Libraries/LibJS/Flap && \
		env -i HOME="$$HOME" PATH="$$HOME/.cargo/bin:/usr/bin:/bin" cargo build --release \
			--target-dir $(BUILD_WORK)/ladybird/xios-host-cargo --bin flapc --bin generate-libjs-bytecode && \
		cp $(BUILD_WORK)/ladybird/xios-host-cargo/release/{flapc,generate-libjs-bytecode} $(LADYBIRD_HOST_BIN)/; \
	fi
	if [ ! -f $(BUILD_WORK)/ladybird/build/build.ninja ]; then \
		cd $(BUILD_WORK)/ladybird/build && cmake .. \
			-G Ninja \
			$(QT6_MODULE_CMAKE_FLAGS) \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_CXX_FLAGS="$(CXXFLAGS) -include $(QT6_IOSEXEC_FIXUP_H) -D__IOS__ -mcpu=$(LADYBIRD_CPU)" \
			-DCMAKE_OBJCXX_FLAGS="$(CXXFLAGS) -include $(QT6_IOSEXEC_FIXUP_H) -D__IOS__ -mcpu=$(LADYBIRD_CPU)" \
			-DCMAKE_AR=/usr/bin/llvm-ar \
			-DCMAKE_RANLIB=/usr/bin/llvm-ranlib \
			-DLAGOM_USE_LINKER=LLD \
			-DIOS=ON \
			-DBUILD_SHARED_LIBS=OFF \
			-DCMAKE_INSTALL_LIBEXECDIR=libexec/ladybird \
			-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
			-DCMAKE_INSTALL_RPATH=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
			-DLADYBIRD_ANGLE_DIR=$(BUILD_BASE)$(MEMO_PREFIX)/lib/angle \
			-DLADYBIRD_PDFJS_DIR=$(LADYBIRD_PDFJS_DIR) \
			-DLB_HOST_RUST_BIN_DIR=$(LADYBIRD_HOST_BIN) \
			-DRUST_TARGET_TRIPLE=$(RUST_TARGET) \
			-DENABLE_GUI_TARGETS=ON \
			-DENABLE_INSTALL_HEADERS=OFF \
			-DENABLE_INSTALL_FREEDESKTOP_FILES=ON \
			-DENABLE_LTO_FOR_RELEASE=ON \
			-DENABLE_CRANELIFT_JIT=OFF \
			-DENABLE_LAGOM_CCACHE=OFF \
			-DBUILD_TESTING=OFF \
			-DVCPKG_ROOT=; \
	fi
	+$(LADYBIRD_CARGO) ninja -C $(BUILD_WORK)/ladybird/build ladybird
	+DESTDIR="$(BUILD_STAGE)/ladybird" cmake --install $(BUILD_WORK)/ladybird/build --component ladybird_Runtime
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
