ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# WebKitGTK 2.54 (GTK3 API 4.1) for the Epiphany 43 / Geary 46 lane, built with libc++ 23 headers
# over the system libc++ dylib ("mode B", setup-webkit-libcxx.sh). Until 2026-12-08 this recipe was
# webkitgtk-modern.mk (ports/webkitgtk-modern, build_work/webkitgtk-modern), beside a 2.44.4
# webkitgtk.mk that built the same four debs; the 2.44 recipe was deleted and this one took its
# name. The deb names and their version line are unchanged. Plan and evidence:
# docs/webkitgtk-toolchain-plan.md.
#
# 2.54 renders with Skia only (no Cairo path); JIT stays off with the C-loop interpreter. No JIT
# lane exists yet; JSC's JIT on Dopamine needs the separated W^X heap Bun's JSC uses
# (x11/docs/ios-wiki/jit-memory.md; port-review/O2.md question 1).

SUBPROJECTS       += webkitgtk
WEBKITGTK_VERSION := 2.54.6
# Immutable commit of tag webkitgtk-2.54.6 (peeled), used to hydrate the files the release
# tarball prunes for Apple ports.
WEBKITGTK_COMMIT  := 57bd049a46a7b7259b5c6af5acc9d4ac8322b752
DEB_WEBKITGTK_V   ?= $(WEBKITGTK_VERSION)+ios1
WEBKIT_NINJA_JOBS ?= 6

# libc++ headers, kept private to this recipe. Pinned to the host clang's release line, because
# libc++ only supports recent compilers. The tarball is the LLVM source release, unpacked for
# libcxx/ only.
# WEBKIT_LIBCXX_DIR and its .complete rule live in cxx-modern-libcxx.mk (shared with kwin).

# Hydration must happen BEFORE the patch stack: patch 0022 builds OSLogPrintStream.mm and patch
# 0020 includes cocoa/Entitlements.h, both pruned from the tarball.
webkitgtk-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://webkitgtk.org/releases/webkitgtk-$(WEBKITGTK_VERSION).tar.xz)
	$(call EXTRACT_TAR,webkitgtk-$(WEBKITGTK_VERSION).tar.xz,webkitgtk-$(WEBKITGTK_VERSION),webkitgtk)
	bash $(BUILD_FIXES)/hydrate-webkit-apple-sources.sh $(BUILD_WORK)/webkitgtk $(WEBKITGTK_COMMIT)
	$(call DO_PATCH,webkitgtk,webkitgtk,-p1)
	@# Fail loudly if any patch did not apply (.rej files).
	@if find $(BUILD_WORK)/webkitgtk -name '*.rej' | grep -q .; then \
		echo "ERROR: webkitgtk patch stack left rejects"; \
		find $(BUILD_WORK)/webkitgtk -name '*.rej'; exit 1; fi

webkitgtk-configure: webkitgtk-setup $(WEBKIT_LIBCXX_DIR)/.complete
	# Keep CMake/Ninja's build tree so a failed 1,600-step engine build can resume
	# after a narrow source patch. Version changes are handled by EXTRACT_TAR.
	# WebKit's FindWayland selects the target scanner from BUILD_BASE when
	# cross-compiling, then tries to execute that arm64 Mach-O on Linux. Use
	# Wayland's version-matched build-machine scanner for protocol codegen.
	# WebGL stays in WebKitWebProcess (no GPU process). The bundled ANGLE
	# runs its GL-over-EGL backend on the system ANGLE (Metal), patches 0012,
	# 0028 and 0029. Never tested on the iPad (port-review/O2.md).
	cd $(BUILD_WORK)/webkitgtk && cmake -S . -B build -GNinja \
		$(DEFAULT_CMAKE_FLAGS) \
		-DCMAKE_CXX_COMPILER=$(WEBKIT_LIBCXX_DIR)/bin/cxx \
		-DPORT=GTK \
		-DCMAKE_BUILD_TYPE=Release \
		-DPKG_CONFIG_EXECUTABLE=$(BUILD_TOOLS)/cross-pkg-config \
		-DWAYLAND_SCANNER=$(BUILD_WORK)/wayland/native-root/bin/wayland-scanner \
		-DGETTEXT_MSGFMT_EXECUTABLE=/usr/bin/msgfmt \
		-DGETTEXT_MSGMERGE_EXECUTABLE=/usr/bin/msgmerge \
		-DUSE_GSTREAMER=OFF \
		-DGLIB_COMPILE_RESOURCES_EXECUTABLE=/usr/bin/glib-compile-resources \
		-DUSE_SYSTEM_SYSPROF_CAPTURE=OFF \
		-DUSE_SYSPROF_CAPTURE=OFF \
		-DUSE_SYSTEM_UNIFDEF=ON \
		-DUSE_GTK4=OFF \
		-DENABLE_QUARTZ_TARGET=OFF \
		-DENABLE_WAYLAND_TARGET=ON \
		-DENABLE_X11_TARGET=ON \
		-DENABLE_INTROSPECTION=OFF \
		-DENABLE_DOCUMENTATION=OFF \
		-DENABLE_API_TESTS=OFF \
		-DENABLE_LAYOUT_TESTS=OFF \
		-DENABLE_MINIBROWSER=OFF \
		-DENABLE_WEBDRIVER=OFF \
		-DENABLE_BUBBLEWRAP_SANDBOX=OFF \
		-DENABLE_JOURNALD_LOG=OFF \
		-DENABLE_GAMEPAD=OFF \
		-DENABLE_SPEECH_SYNTHESIS=OFF \
		-DUSE_GBM=OFF \
		-DUSE_LIBDRM=OFF \
		-DENABLE_GPU_PROCESS=OFF \
		-DENABLE_WEBGL=ON \
		-DENABLE_VIDEO=OFF \
		-DENABLE_WEB_AUDIO=OFF \
		-DENABLE_MEDIA_STREAM=OFF \
		-DENABLE_MEDIA_RECORDER=OFF \
		-DENABLE_WEB_CODECS=OFF \
		-DENABLE_WEB_RTC=OFF \
		-DENABLE_ENCRYPTED_MEDIA=OFF \
		-DENABLE_PDFJS=OFF \
		-DENABLE_SPELLCHECK=OFF \
		-DUSE_AVIF=OFF \
		-DUSE_JPEGXL=OFF \
		-DUSE_WOFF2=OFF \
		-DUSE_LCMS=OFF \
		-DUSE_LIBHYPHEN=OFF \
		-DUSE_LIBBACKTRACE=OFF \
		-DUSE_LIBSECRET=ON \
		-DENABLE_XSLT=ON \
		-DENABLE_JIT=OFF \
		-DENABLE_DFG_JIT=OFF \
		-DENABLE_FTL_JIT=OFF \
		-DENABLE_WEBASSEMBLY=OFF \
		-DENABLE_WEBASSEMBLY_BBQJIT=OFF \
		-DENABLE_WEBASSEMBLY_OMGJIT=OFF \
		-DENABLE_SAMPLING_PROFILER=OFF \
		-DENABLE_C_LOOP=ON

ifneq ($(wildcard $(BUILD_WORK)/webkitgtk/.build_complete),)
webkitgtk:
	@echo "Using previously built WebKitGTK."
else
webkitgtk: webkitgtk-configure xios-egl-shim at-spi2-core cairo gdk-pixbuf gtk+3.0 libgcrypt libsecret libsoup3 libtasn1 libwebp libxslt
	cd $(BUILD_WORK)/webkitgtk && ninja -C build -j$(WEBKIT_NINJA_JOBS) WebKit
	+DESTDIR="$(BUILD_STAGE)/webkitgtk" ninja -C $(BUILD_WORK)/webkitgtk/build install
	$(call AFTER_BUILD,copy)
endif

webkitgtk-wtf: webkitgtk-configure
	cd $(BUILD_WORK)/webkitgtk && ninja -C build -j$(WEBKIT_NINJA_JOBS) WTF

webkitgtk-jsc: webkitgtk-configure
	cd $(BUILD_WORK)/webkitgtk && ninja -C build -j$(WEBKIT_NINJA_JOBS) JavaScriptCore

webkitgtk-webcore: webkitgtk-configure
	cd $(BUILD_WORK)/webkitgtk && ninja -C build -j$(WEBKIT_NINJA_JOBS) WebCore

webkitgtk-webkit: webkitgtk-configure
	cd $(BUILD_WORK)/webkitgtk && ninja -C build -j$(WEBKIT_NINJA_JOBS) WebKit

webkitgtk-package: webkitgtk-stage
	rm -rf $(BUILD_DIST)/libjavascriptcoregtk-4.1-0 \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-dev \
		$(BUILD_DIST)/libwebkit2gtk-4.1-0 \
		$(BUILD_DIST)/libwebkit2gtk-4.1-dev
	mkdir -p \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig \
		$(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/libwebkit2gtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig

	# JavaScriptCore runtime: versioned library plus the command-line shell.
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libjavascriptcoregtk-4.1.0*.dylib \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	if [ -f "$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1/jsc" ]; then \
		mkdir -p $(BUILD_DIST)/libjavascriptcoregtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1; \
		cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1/jsc \
			$(BUILD_DIST)/libjavascriptcoregtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1; \
	fi

	# JavaScriptCore development headers, pkg-config file and linker symlink.
	mkdir -p $(BUILD_DIST)/libjavascriptcoregtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1/JavaScriptCore \
		$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1/jsc \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libjavascriptcoregtk-4.1.dylib \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/javascriptcoregtk-4.1.pc \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig

	# WebKitGTK runtime: versioned library, web/network processes, injected
	# bundle and translations.
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libwebkit2gtk-4.1.0*.dylib \
		$(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	if [ -d "$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/webkit2gtk-4.1" ]; then \
		cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/webkit2gtk-4.1 \
			$(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib; \
	fi
	if [ -d "$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1" ]; then \
		mkdir -p $(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1; \
		cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1/WebKit* \
			$(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/webkit2gtk-4.1; \
	fi
	if [ -d "$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/locale" ]; then \
		mkdir -p $(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share; \
		cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/locale \
			$(BUILD_DIST)/libwebkit2gtk-4.1-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share; \
	fi

	# Procursus links target Mach-O files through libiosexec using @rpath, but
	# WebKit's install step strips its build-tree rpaths. Give the JSC shell,
	# helper processes, and runtime libraries a stable rootless lookup path
	# before SIGN; otherwise the helpers abort before JavaScript/WebKit starts.
	for root in \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-0 \
		$(BUILD_DIST)/libwebkit2gtk-4.1-0; do \
		find $$root -type f -exec sh -c 'file "$$1" | grep -q "Mach-O" && \
			$(I_N_T) -add_rpath $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib "$$1" 2>/dev/null || true' sh {} \;; \
	done

	# WebKitGTK and web-extension development surfaces.
	mkdir -p $(BUILD_DIST)/libwebkit2gtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1/webkit \
		$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1/webkit2 \
		$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1/webkitdom \
		$(BUILD_DIST)/libwebkit2gtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/webkitgtk-4.1
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libwebkit2gtk-4.1.dylib \
		$(BUILD_DIST)/libwebkit2gtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/webkit2gtk-4.1.pc \
		$(BUILD_STAGE)/webkitgtk/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/webkit2gtk-web-extension-4.1.pc \
		$(BUILD_DIST)/libwebkit2gtk-4.1-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig

	$(call SIGN,libjavascriptcoregtk-4.1-0,general.xml)
	# WebGL's bundled ANGLE backend opens AGX/IOGPU from WebKitWebProcess.
	# The GPU-client profile deliberately excludes Procursus general.xml's
	# no-container entitlement, which prevents graphics user-client access.
	$(call SIGN,libwebkit2gtk-4.1-0,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,libjavascriptcoregtk-4.1-0,DEB_WEBKITGTK_V)
	$(call PACK,libjavascriptcoregtk-4.1-dev,DEB_WEBKITGTK_V)
	$(call PACK,libwebkit2gtk-4.1-0,DEB_WEBKITGTK_V)
	$(call PACK,libwebkit2gtk-4.1-dev,DEB_WEBKITGTK_V)

	rm -rf $(BUILD_DIST)/libjavascriptcoregtk-4.1-0 \
		$(BUILD_DIST)/libjavascriptcoregtk-4.1-dev \
		$(BUILD_DIST)/libwebkit2gtk-4.1-0 \
		$(BUILD_DIST)/libwebkit2gtk-4.1-dev

.PHONY: webkitgtk webkitgtk-setup webkitgtk-configure webkitgtk-wtf webkitgtk-jsc \
	webkitgtk-webcore webkitgtk-webkit webkitgtk-package
