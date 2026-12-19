ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Shared Apple/Darwin flags for the Qt 6 module cross builds (qtshadertools, qtdeclarative,
# qtwayland, qtsvg, qtimageformats); qtbase.mk documents the WHY of each flag. Variables
# use recursive (=) assignment so include order never matters.

QT6_VERSION = 6.10.3
QT6_MINOR   = 6.10

# Host Qt tree. Provides host-side moc, rcc, uic, qsb, qmlcachegen, qtwaylandscanner.
QT6_HOST_PATH ?= $(BUILD_TOOLS)/host-qt-$(QT6_VERSION)

# $(call QT6_MODULE_URL,qtsvg) -> official submodule tarball URL (6.10.x uses the plain everywhere-src name).
# On a version bump use `make rebuild-<pkg>-package`: EXTRACT_TAR re-extracts a tree whose recorded
# tarball differs (FIX_STRATEGIES 8.78), but trees extracted before 2026-12-06 carry no record.
QT6_MODULE_URL = https://download.qt.io/archive/qt/$(QT6_MINOR)/$(QT6_VERSION)/submodules/$(1)-everywhere-src-$(QT6_VERSION).tar.xz

# Compiler wrappers: neutralize meson/cmake probe -Werror on -Wunused-command-line-argument
QT6_CC_NOUNUSED  := $(BUILD_TOOLS)/cc-nounused
QT6_CXX_NOUNUSED := $(BUILD_TOOLS)/cxx-nounused

$(QT6_CC_NOUNUSED):
	@if [ ! -x "$@" ]; then \
		mkdir -p $(BUILD_TOOLS); \
		printf '#!/usr/bin/env bash\nexec $(CC) "$$@" -Wno-unused-command-line-argument\n' > $(QT6_CC_NOUNUSED); \
		printf '#!/usr/bin/env bash\nexec $(CXX) "$$@" -Wno-unused-command-line-argument\n' > $(QT6_CXX_NOUNUSED); \
		chmod +x $(QT6_CC_NOUNUSED) $(QT6_CXX_NOUNUSED); \
	fi

# build_base's staged stdlib.h/unistd.h force-include libiosexec.h, whose `#define system
# ie_system` mangles C++ members named system() (QRandomGenerator64::system,
# QLocale::system) — qtdeclarative hits both. This fixup is force-included in every
# C++/ObjC++ TU (see CMAKE_CXX/OBJCXX in QT6_MODULE_CMAKE_FLAGS below): C TUs keep the
# full interposition, C++ TUs keep the exec* reroute (QProcess needs it) but drop the
# `system` macro. Usage in a -setup recipe: $(call QT6_WRITE_IOSEXEC_FIXUP)
# Written only when it changes: every object depends on it, so a new mtime rebuilds the whole tree.
# The `\#` escapes are mandatory: an unescaped `#` inside a make variable value starts a
# comment; \# expands to a literal # that the recipe shell then sees.
QT6_IOSEXEC_FIXUP_H = $(BUILD_TOOLS)/qt-ios-iosexec-fixup.h
QT6_WRITE_IOSEXEC_FIXUP = \
	printf '%s\n' \
		'\#include <stdlib.h>' \
		'\#include <unistd.h>' \
		'\#ifdef __cplusplus' \
		'\#ifdef __APPLE__' \
		'\#include <_xlocale.h>' \
		'\#include <xlocale/_stdlib.h>' \
		'\#endif' \
		'\#undef system' \
		'\#endif' > $(QT6_IOSEXEC_FIXUP_H).new; \
	cmp -s $(QT6_IOSEXEC_FIXUP_H).new $(QT6_IOSEXEC_FIXUP_H) || cp $(QT6_IOSEXEC_FIXUP_H).new $(QT6_IOSEXEC_FIXUP_H); \
	rm -f $(QT6_IOSEXEC_FIXUP_H).new

# Each module is an independent cmake project and re-runs the same probing as qtbase.mk,
# so each needs the full flag set. Notable ones beyond the obvious feature flags:
#   - *_LINKER_FLAGS include the iOS stand-in frameworks: ObjC++ sources compile fine but
#     their UIKit/objc link deps hide behind `CONDITION IOS` blocks that are false under
#     the Darwin masquerade — qtdeclarative's QtQuick Controls iOS style (qquickiostheme.mm)
#     died on _OBJC_CLASS_$$_UIColor + _objc_msgSend without -lobjc.
QT6_IOS_FRAMEWORKS = -framework UIKit -framework CoreServices -framework MobileCoreServices -framework Security -lobjc
QT6_MODULE_CMAKE_FLAGS = \
	$(DEFAULT_CMAKE_FLAGS) \
	-DCMAKE_C_COMPILER="$(QT6_CC_NOUNUSED)" \
	-DCMAKE_CXX_COMPILER="$(QT6_CXX_NOUNUSED)" \
	-DCMAKE_AR="$(shell command -v $(GNU_HOST_TRIPLE)-ar || command -v llvm-ar)" \
	-DCMAKE_RANLIB="$(shell command -v $(GNU_HOST_TRIPLE)-ranlib || command -v llvm-ranlib)" \
	-DCMAKE_SHARED_LINKER_FLAGS="$(LDFLAGS) $(QT6_IOS_FRAMEWORKS)" \
	-DCMAKE_MODULE_LINKER_FLAGS="$(LDFLAGS) $(QT6_IOS_FRAMEWORKS)" \
	-DCMAKE_EXE_LINKER_FLAGS="$(LDFLAGS) $(QT6_IOS_FRAMEWORKS)" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET= \
	-DQT_NO_APPLE_SDK_AND_XCODE_CHECK=ON \
	-DQT_INTERNAL_APPLE_SDK_VERSION=16.4 \
	-DQT_INTERNAL_XCODE_VERSION=15.0 \
	-DCMAKE_OBJC_FLAGS="$(CFLAGS)" \
	-DCMAKE_CXX_FLAGS="$(CXXFLAGS) -include $(QT6_IOSEXEC_FIXUP_H)" \
	-DCMAKE_OBJCXX_FLAGS="$(CXXFLAGS) -include $(QT6_IOSEXEC_FIXUP_H)" \
	-DQT_HOST_PATH=$(QT6_HOST_PATH) \
	-DQT_HOST_PATH_CMAKE_DIR=$(QT6_HOST_PATH)/lib/cmake \
	-DBUILD_SHARED_LIBS=ON \
	-DQT_BUILD_EXAMPLES=OFF \
	-DQT_BUILD_TESTS=OFF \
	-DQT_BUILD_BENCHMARKS=OFF

# Staged libxpc/os_log headers shadow the 16.4 SDK (see qtbase.mk step 4). Procursus
# `setup` re-stages both on every make, so every module -setup must call this — a
# driver-level cleanup gets undone by the next module's make (qtdeclarative's
# qsgrhisupport_mac.mm proved it). Idempotent. Usage: $(call QT6_RM_SHADOW_HEADERS)
QT6_RM_SHADOW_HEADERS = \
	rm -rf $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xpc; \
	rm -f $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/os/log.h

# The core Darwin-vs-iOS fix from qtbase.mk, as a callable for module source trees: disable
# `CONDITION MACOS` blocks only (APPLE/UIKIT/NOT MACOS stay untouched; `MACOS([^X])` spares
# MACOSX). Usage: $(call QT6_DISABLE_MACOS_CONDITIONS,<build_work dir name>)
QT6_DISABLE_MACOS_CONDITIONS = \
	find $(BUILD_WORK)/$(1)/src -name CMakeLists.txt -exec \
		sed -i -E 's/CONDITION MACOS([^X])/CONDITION MACOS AND FALSE\1/g; s/CONDITION MACOS$$/CONDITION MACOS AND FALSE/' {} +

# Official Qt CVE diffs for this lane (x11/ports/qt610-cve), applied once per extracted tree (the
# .xios-cve-applied marker). Any patch failure is a hard failure, a silent partial fix being worse
# than none: a rejected hunk, a missing file, or a diff already applied (`patch -N` exits 1 and
# writes a .rej for it). A tree left half patched needs `make rebuild-<pkg>-package`, as with DO_PATCH.
# Usage in a -setup recipe: $(call QT6_APPLY_CVE,<module>)   (module = build_work dir name = qtbase, qtsvg, ...)
QT6_APPLY_CVE = \
	if [ ! -e $(BUILD_WORK)/$(1)/.xios-cve-applied ]; then \
		for p in $$(ls $(XIOS_X11_DIR)/ports/qt610-cve/$(1)-CVE-*.diff 2>/dev/null | sort -V); do \
			patch -p1 -N -s --no-backup-if-mismatch -d $(BUILD_WORK)/$(1) < $$p || \
				{ echo "ERROR: Qt CVE diff $$p failed in $(1)"; exit 1; }; \
		done; \
		touch $(BUILD_WORK)/$(1)/.xios-cve-applied; \
	fi

# --- Host Qt 6 Bootstrapping Rules ---
# Provides native host tools (moc, rcc, uic, qsb, qmlprofiler, qtwaylandscanner) in $(QT6_HOST_PATH).

$(QT6_HOST_PATH)/libexec/moc: $(QT6_CC_NOUNUSED)
	@if [ -x "$@" ]; then \
		echo "Using previously built host-qtbase ($@)."; \
		exit 0; \
	fi; \
	echo "==> Building HOST Qt6 base ($(QT6_VERSION)) into $(QT6_HOST_PATH)..."; \
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://download.qt.io/archive/qt/$(QT6_MINOR)/$(QT6_VERSION)/submodules/qtbase-everywhere-src-$(QT6_VERSION).tar.xz); \
	rm -rf $(BUILD_WORK)/host-qtbase-src $(BUILD_WORK)/host-qtbase-build; \
	mkdir -p $(BUILD_WORK)/host-qtbase-src $(BUILD_WORK)/host-qtbase-build; \
	tar -xf $(BUILD_SOURCE)/qtbase-everywhere-src-$(QT6_VERSION).tar.xz -C $(BUILD_WORK)/host-qtbase-src --strip-components=1; \
	cd $(BUILD_WORK)/host-qtbase-build && \
		env CC="$(CC_FOR_BUILD)" CXX="$(CXX_FOR_BUILD)" CFLAGS="$(CFLAGS_FOR_BUILD)" CXXFLAGS="$(CXXFLAGS_FOR_BUILD)" LDFLAGS="$(LDFLAGS_FOR_BUILD)" \
		cmake $(BUILD_WORK)/host-qtbase-src -G Ninja \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_INSTALL_PREFIX="$(QT6_HOST_PATH)" \
			-DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF \
			-DFEATURE_gui=ON -DFEATURE_widgets=ON \
			-DFEATURE_dbus=ON -DFEATURE_dbus_linked=OFF \
			-DFEATURE_network=OFF -DFEATURE_sql=OFF -DFEATURE_testlib=OFF \
			-DFEATURE_printsupport=OFF -DFEATURE_opengl=OFF -DINPUT_opengl=no \
			-DFEATURE_vulkan=OFF -DFEATURE_xcb=OFF -DFEATURE_xkbcommon=OFF \
			-DFEATURE_wayland=ON \
			-DFEATURE_fontconfig=OFF -DFEATURE_glib=OFF -DFEATURE_icu=OFF \
			-DFEATURE_openssl=OFF -DINPUT_openssl=no \
			-DFEATURE_system_textmarkdownreader=OFF \
			-DQT_QPA_DEFAULT_PLATFORM=offscreen; \
	ninja -C $(BUILD_WORK)/host-qtbase-build install; \
	rm -rf $(BUILD_WORK)/host-qtbase-src $(BUILD_WORK)/host-qtbase-build; \
	echo "==> HOST Qt6 base installed: $$($(QT6_HOST_PATH)/libexec/moc --version)"

$(QT6_HOST_PATH)/bin/qsb: $(QT6_HOST_PATH)/libexec/moc
	@if [ -x "$@" ]; then \
		echo "Using previously built host-qtshadertools ($@)."; \
		exit 0; \
	fi; \
	echo "==> Building HOST Qt6 shadertools into $(QT6_HOST_PATH)..."; \
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call QT6_MODULE_URL,qtshadertools)); \
	rm -rf $(BUILD_WORK)/host-qtshadertools-src $(BUILD_WORK)/host-qtshadertools-build; \
	mkdir -p $(BUILD_WORK)/host-qtshadertools-src $(BUILD_WORK)/host-qtshadertools-build; \
	tar -xf $(BUILD_SOURCE)/qtshadertools-everywhere-src-$(QT6_VERSION).tar.xz -C $(BUILD_WORK)/host-qtshadertools-src --strip-components=1; \
	cd $(BUILD_WORK)/host-qtshadertools-build && \
		env CC="$(CC_FOR_BUILD)" CXX="$(CXX_FOR_BUILD)" CFLAGS="$(CFLAGS_FOR_BUILD)" CXXFLAGS="$(CXXFLAGS_FOR_BUILD)" LDFLAGS="$(LDFLAGS_FOR_BUILD)" \
		cmake $(BUILD_WORK)/host-qtshadertools-src -G Ninja \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_INSTALL_PREFIX="$(QT6_HOST_PATH)" \
			-DCMAKE_PREFIX_PATH="$(QT6_HOST_PATH)" \
			-DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF; \
	ninja -C $(BUILD_WORK)/host-qtshadertools-build install; \
	rm -rf $(BUILD_WORK)/host-qtshadertools-src $(BUILD_WORK)/host-qtshadertools-build; \
	echo "==> HOST Qt6 shadertools installed"

$(QT6_HOST_PATH)/libexec/qmlcachegen: $(QT6_HOST_PATH)/bin/qsb
	@if [ -x "$@" ]; then \
		echo "Using previously built host-qtdeclarative ($@)."; \
		exit 0; \
	fi; \
	echo "==> Building HOST Qt6 declarative tools into $(QT6_HOST_PATH)..."; \
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call QT6_MODULE_URL,qtdeclarative)); \
	rm -rf $(BUILD_WORK)/host-qtdeclarative-src $(BUILD_WORK)/host-qtdeclarative-build; \
	mkdir -p $(BUILD_WORK)/host-qtdeclarative-src $(BUILD_WORK)/host-qtdeclarative-build; \
	tar -xf $(BUILD_SOURCE)/qtdeclarative-everywhere-src-$(QT6_VERSION).tar.xz -C $(BUILD_WORK)/host-qtdeclarative-src --strip-components=1; \
	cd $(BUILD_WORK)/host-qtdeclarative-build && \
		env CC="$(CC_FOR_BUILD)" CXX="$(CXX_FOR_BUILD)" CFLAGS="$(CFLAGS_FOR_BUILD)" CXXFLAGS="$(CXXFLAGS_FOR_BUILD)" LDFLAGS="$(LDFLAGS_FOR_BUILD)" \
		cmake $(BUILD_WORK)/host-qtdeclarative-src -G Ninja \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_INSTALL_PREFIX="$(QT6_HOST_PATH)" \
			-DCMAKE_PREFIX_PATH="$(QT6_HOST_PATH)" \
			-DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF \
			-DFEATURE_qml_jit=OFF -DFEATURE_qml_profiler=OFF -DFEATURE_qml_preview=OFF; \
	ninja -C $(BUILD_WORK)/host-qtdeclarative-build || ninja -C $(BUILD_WORK)/host-qtdeclarative-build -j2; \
	ninja -C $(BUILD_WORK)/host-qtdeclarative-build install; \
	rm -rf $(BUILD_WORK)/host-qtdeclarative-src $(BUILD_WORK)/host-qtdeclarative-build; \
	echo "==> HOST Qt6 declarative tools installed"

# Host Qt Linguist tools (lrelease, lconvert, lupdate; since 2026-12-07, PORT_REVIEW question 65).
# ECM's ecm_install_po_files_as_qm() runs find_package(Qt6 COMPONENTS LinguistTools REQUIRED),
# which a cross build resolves in QT_HOST_PATH (Qt6Config looks up *Tools packages there), and
# turns each framework's poqm/*.po into .qm files. Without these, about 60 KDE recipes commented
# the call out and shipped no Qt-style translations. The rest of qttools is not built on the host;
# libclang (lupdate's C++ parser) is off, lupdate keeps its built-in parser.
$(QT6_HOST_PATH)/bin/lrelease: $(QT6_HOST_PATH)/libexec/qmlcachegen
	@if [ -x "$@" ]; then \
		echo "Using previously built host-qttools ($@)."; \
		exit 0; \
	fi; \
	echo "==> Building HOST Qt6 Linguist tools into $(QT6_HOST_PATH)..."; \
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call QT6_MODULE_URL,qttools)); \
	rm -rf $(BUILD_WORK)/host-qttools-src $(BUILD_WORK)/host-qttools-build; \
	mkdir -p $(BUILD_WORK)/host-qttools-src $(BUILD_WORK)/host-qttools-build; \
	tar -xf $(BUILD_SOURCE)/qttools-everywhere-src-$(QT6_VERSION).tar.xz -C $(BUILD_WORK)/host-qttools-src --strip-components=1; \
	cd $(BUILD_WORK)/host-qttools-build && \
		env CC="$(CC_FOR_BUILD)" CXX="$(CXX_FOR_BUILD)" CFLAGS="$(CFLAGS_FOR_BUILD)" CXXFLAGS="$(CXXFLAGS_FOR_BUILD)" LDFLAGS="$(LDFLAGS_FOR_BUILD)" \
		cmake $(BUILD_WORK)/host-qttools-src -G Ninja \
			-DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_INSTALL_PREFIX="$(QT6_HOST_PATH)" \
			-DCMAKE_PREFIX_PATH="$(QT6_HOST_PATH)" \
			-DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF \
			-DFEATURE_linguist=ON -DFEATURE_clang=OFF \
			-DFEATURE_assistant=OFF -DFEATURE_designer=OFF -DFEATURE_distancefieldgenerator=OFF \
			-DFEATURE_pixeltool=OFF -DFEATURE_qdoc=OFF -DFEATURE_qdbus=OFF -DFEATURE_qtdiag=OFF \
			-DFEATURE_qtattributionsscanner=OFF -DFEATURE_qtplugininfo=OFF -DFEATURE_qev=OFF; \
	ninja -C $(BUILD_WORK)/host-qttools-build install; \
	rm -rf $(BUILD_WORK)/host-qttools-src $(BUILD_WORK)/host-qttools-build; \
	test -x $@; \
	echo "==> HOST Qt6 Linguist tools installed"

$(QT6_HOST_PATH)/libexec/qtwaylandscanner: $(QT6_HOST_PATH)/libexec/moc
	@if [ -x "$@" ]; then \
		echo "Using previously built qtwaylandscanner ($@)."; \
		exit 0; \
	fi; \
	echo "ERROR: qtwaylandscanner missing in $(QT6_HOST_PATH); rebuild host-qtbase" >&2; \
	exit 1

ifneq ($(wildcard $(QT6_HOST_PATH)/libexec/moc),)
host-qtbase:
	@echo "Using previously built host-qtbase."
else
host-qtbase: $(QT6_HOST_PATH)/libexec/moc
endif

ifneq ($(wildcard $(QT6_HOST_PATH)/bin/qsb),)
host-qtshadertools:
	@echo "Using previously built host-qtshadertools."
else
host-qtshadertools: $(QT6_HOST_PATH)/bin/qsb
endif

ifneq ($(wildcard $(QT6_HOST_PATH)/libexec/qmlcachegen),)
host-qtdeclarative:
	@echo "Using previously built host-qtdeclarative."
else
host-qtdeclarative: $(QT6_HOST_PATH)/libexec/qmlcachegen
endif

ifneq ($(wildcard $(QT6_HOST_PATH)/bin/lrelease),)
host-qttools:
	@echo "Using previously built host-qttools."
else
host-qttools: $(QT6_HOST_PATH)/bin/lrelease
endif

ifneq ($(wildcard $(QT6_HOST_PATH)/libexec/qtwaylandscanner),)
host-qtwayland:
	@echo "Using previously built host-qtwayland."
else
host-qtwayland: host-qtbase
endif

host-qt6: host-qtbase host-qtshadertools host-qtdeclarative host-qtwayland host-qttools

qt6-all: qtbase qtshadertools qtdeclarative qtwayland qtsvg qt5compat qtimageformats qtsensors qttools
qt6-all-package: qtbase-package qtshadertools-package qtdeclarative-package qtwayland-package qtsvg-package qt5compat-package qtimageformats-package qtsensors-package qttools-package

.PHONY: host-qtbase host-qtshadertools host-qtdeclarative host-qtwayland host-qttools host-qt6 qt6-all qt6-all-package
