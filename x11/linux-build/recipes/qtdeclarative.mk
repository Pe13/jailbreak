ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# FEATURE_qml_jit=ON since +ios2: QV4's baseline JIT (and the Yarr regexp JIT) run on the device.
# Upstream never got there on our build for two reasons, neither of them an iOS rule:
#  1. configure.cmake only allows arm64 JIT for ANDROID/LINUX/IOS/..., and we configure as Darwin
#     (CMake IOS is false), so -DFEATURE_qml_jit=ON was refused.
#  2. OSAllocatorPosix maps JIT chunks with MAP_JIT on Darwin and canAllocateExecutableMemory() probes
#     with MAP_JIT. MAP_JIT is EINVAL for our fakesigned processes, so the engine silently fell back to
#     the interpreter.
# Port patch 0001 (was recipes/qtdeclarative-ios-jit.patch) adds an APPLE arm64 entry to the feature condition, drops MAP_JIT on iOS
# (JIT pages are plain RW anonymous memory; the assembler's existing W^X flip mprotects each linked range
# RW -> RX, which iOS allows), and replaces the probe with a real execute test run once per process under
# a SIGBUS/SIGSEGV/SIGILL guard: if it faults, QV4 interprets as before. QV4_JIT_PROBE_LOG=1 logs the
# verdict and every new code chunk; QV4_FORCE_INTERPRETER=1 turns the JIT off. No entitlement needed.
# +ios3: QQuickShortcutContext ignores hidden windows (QTBUG-146992, now port patch 0002), so
# plasma-desktop +ios12 can drop Plasma 6.7's `enabled: dialog.visible` popup workaround.
# +ios4/+ios5: the patches moved to x11/ports/qtdeclarative/patches (DO_PATCH), and the Q_OS_IOS Flickable hunk
# (fixed deceleration 5000 instead of the theme's 1500) is gone: the theme-hint path reads fine on the
# iPad (port review O3, PORT_REVIEW question 51).
# Software scenegraph (QT_QUICK_BACKEND=software, QPainter raster) is the first-light fallback over
# wayland-shm; QtQuick's OpenGL path also resolves EGL/GLES through ANGLE/Metal for accelerated clients.

SUBPROJECTS           += qtdeclarative
QTDECLARATIVE_VERSION := 6.10.3
DEB_QTDECLARATIVE_V   ?= $(QTDECLARATIVE_VERSION)+ios5

qtdeclarative-setup: setup host-qtdeclarative
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call QT6_MODULE_URL,qtdeclarative))
	$(call EXTRACT_TAR,qtdeclarative-everywhere-src-$(QTDECLARATIVE_VERSION).tar.xz,qtdeclarative-everywhere-src-$(QTDECLARATIVE_VERSION),qtdeclarative)
	$(call QT6_DISABLE_MACOS_CONDITIONS,qtdeclarative)
	$(call QT6_APPLY_CVE,qtdeclarative)
	$(call DO_PATCH,qtdeclarative,qtdeclarative,-p1)
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)

ifneq ($(wildcard $(BUILD_WORK)/qtdeclarative/.build_complete),)
qtdeclarative:
	@echo "Using previously built qtdeclarative."
else
qtdeclarative: qtdeclarative-setup $(QT6_CC_NOUNUSED) qtshadertools qtbase
	mkdir -p $(BUILD_WORK)/qtdeclarative/build
# 6.10 lane: qml_profiler/qml_preview are OFF on host AND target (they require QtNetwork+qml_network, which the host
# Qt does not build; neither tool is useful on device).
	cd $(BUILD_WORK)/qtdeclarative/build && cmake .. \
		-G Ninja \
		$(QT6_MODULE_CMAKE_FLAGS) \
		-DFEATURE_qml_jit=ON \
		-DFEATURE_quickcontrols2_macos=OFF \
		-DFEATURE_quickcontrols2_windows=OFF \
		-DFEATURE_qml_profiler=OFF \
		-DFEATURE_qml_preview=OFF \
		-DCMAKE_DISABLE_FIND_PACKAGE_Qt6Test=ON \
		-DCMAKE_DISABLE_FIND_PACKAGE_Qt6Svg=ON \
		-DFEATURE_quick_vectorimage=OFF
# OOM guard, from the old 7.7 GiB Docker VM: qmldom TUs are the memory hogs; the -j12 pass keeps
# its survivors and a -j2 retry finishes the stragglers (a real compile error fails both passes).
	+ninja -j12 -C $(BUILD_WORK)/qtdeclarative/build || ninja -C $(BUILD_WORK)/qtdeclarative/build -j2
	+DESTDIR="$(BUILD_STAGE)/qtdeclarative" ninja -j12 -C $(BUILD_WORK)/qtdeclarative/build install
	$(call AFTER_BUILD,copy)
endif

qtdeclarative-package: qtdeclarative-stage
	rm -rf $(BUILD_DIST)/qt6-declarative $(BUILD_DIST)/qt6-declarative-dev
	mkdir -p $(BUILD_DIST)/qt6-declarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/qt6-declarative-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	# runtime: Qml/Quick dylibs + the whole QML module tree (qmldir + plugin dylibs +
	# compiled QML) + plugins (qmltooling debug connectors). Nested plugin dylibs are
	# fine for SIGN: it find(1)s every Mach-O in the dist dir.
	cp -a $(BUILD_STAGE)/qtdeclarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libQt6*.dylib \
		$(BUILD_DIST)/qt6-declarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	for d in lib/qt6/qml lib/qt6/plugins; do \
		if [ -d "$(BUILD_STAGE)/qtdeclarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d" ]; then \
			mkdir -p $(BUILD_DIST)/qt6-declarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$(dirname $$d); \
			cp -a $(BUILD_STAGE)/qtdeclarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d \
				$(BUILD_DIST)/qt6-declarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d; fi; \
	done

	# dev: headers + cmake + .pc + metatypes + mkspecs/modules glue + target tools/apps
	# (bin holds the `qml` runtime launcher — the on-device QML smoke-test binary — plus
	# qmllint and friends when the cross build produces them).
	for d in include lib/cmake lib/pkgconfig lib/metatypes lib/qt6/mkspecs lib/qt6/modules bin lib/qt6/libexec; do \
		if [ -e "$(BUILD_STAGE)/qtdeclarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d" ]; then \
			mkdir -p $(BUILD_DIST)/qt6-declarative-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$(dirname $$d); \
			cp -a $(BUILD_STAGE)/qtdeclarative/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d \
				$(BUILD_DIST)/qt6-declarative-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d; fi; \
	done

	$(call SIGN,qt6-declarative,general.xml)
	# qt6-declarative-dev carries the target `qml` runtime launcher used for the
	# on-device GL smoke test. That executable creates the ANGLE Metal display, so
	# it needs the GPU entitlement set and must skip general.xml/no-container.
	$(call SIGN,qt6-declarative-dev,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,qt6-declarative,DEB_QTDECLARATIVE_V)
	$(call PACK,qt6-declarative-dev,DEB_QTDECLARATIVE_V)
	rm -rf $(BUILD_DIST)/qt6-declarative $(BUILD_DIST)/qt6-declarative-dev

.PHONY: qtdeclarative qtdeclarative-package
