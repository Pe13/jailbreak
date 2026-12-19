ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# KWin's W-layer configure wants Qt6UiTools; the rest of qttools is desktop apps and
# host-ish tooling (Designer, Linguist, QDoc, Assistant), so UiPlugin/UiTools, CMake metadata
# and the command-line diagnostics qdbus, qtdiag and qtpaths are built, plus the qdbusviewer GUI
# (its own deb, as a plain executable with its XDG desktop entry: patch 0003).

SUBPROJECTS      += qttools
QTTOOLS_VERSION  := 6.10.3
DEB_QTTOOLS_V    ?= $(QTTOOLS_VERSION)+ios4

qttools-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call QT6_MODULE_URL,qttools))
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call QT6_MODULE_URL,qtbase))
	$(call EXTRACT_TAR,qttools-everywhere-src-$(QTTOOLS_VERSION).tar.xz,qttools-everywhere-src-$(QTTOOLS_VERSION),qttools)
	$(call QT6_DISABLE_MACOS_CONDITIONS,qttools)
	sed -i 's/add_subdirectory(qdoc)/# ios-bringup-no-qdoc: add_subdirectory(qdoc)/' $(BUILD_WORK)/qttools/src/CMakeLists.txt
	$(call DO_PATCH,qttools,qttools,-p1)
	tar -xJf $(BUILD_SOURCE)/qtbase-everywhere-src-$(QTTOOLS_VERSION).tar.xz -O \
		qtbase-everywhere-src-$(QTTOOLS_VERSION)/src/tools/qtpaths/qtpaths.cpp \
		> $(BUILD_WORK)/qttools/src/qtpaths/qtpaths.cpp
	# Upstream supports a build without QtLibraryInfo (the qmake property code from qtbase's
	# src/tools/shared): --qt-query and --qtconf then print an error, the path queries still work.
	sed -i 's/QT_CONFIG(settings)/0/' $(BUILD_WORK)/qttools/src/qtpaths/qtpaths.cpp
	! grep -q 'QT_CONFIG(settings)' $(BUILD_WORK)/qttools/src/qtpaths/qtpaths.cpp
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)

ifneq ($(wildcard $(BUILD_WORK)/qttools/.build_complete),)
qttools:
	@echo "Using previously built qttools."
else
qttools: qttools-setup host-qtbase $(QT6_CC_NOUNUSED) qtbase
	mkdir -p $(BUILD_WORK)/qttools/build
	cd $(BUILD_WORK)/qttools/build && cmake .. \
		-G Ninja \
		$(QT6_MODULE_CMAKE_FLAGS) \
		-DFEATURE_assistant=OFF \
		-DFEATURE_designer=OFF \
		-DFEATURE_distancefieldgenerator=OFF \
		-DFEATURE_linguist=OFF \
		-DFEATURE_pixeltool=OFF \
		-DFEATURE_qdbus=ON \
		-DFEATURE_qdoc=OFF \
		-DFEATURE_qtattributionsscanner=OFF \
		-DFEATURE_qtdiag=ON \
		-DFEATURE_qtplugininfo=OFF \
		-DQT_TOOLS_APPLE_BUNDLES=OFF \
		-DQT_INSTALL_XDG_DESKTOP_ENTRIES=ON
	+ninja -j12 -C $(BUILD_WORK)/qttools/build
	+DESTDIR="$(BUILD_STAGE)/qttools" ninja -j12 -C $(BUILD_WORK)/qttools/build install
	$(call AFTER_BUILD,copy)
endif

qttools-package: qttools-stage
	rm -rf $(BUILD_DIST)/qt6-tools $(BUILD_DIST)/qt6-tools-dev $(BUILD_DIST)/qdbusviewer
	mkdir -p $(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/qt6-tools-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

	# runtime: UiTools dylib if this Qt build produces one.
	cp -a $(BUILD_STAGE)/qttools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libQt6*.dylib \
		$(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib 2>/dev/null || true

	# qdbus (D-Bus command line client), qtdiag (Qt platform/GL diagnostics), qtpaths (standard
	# paths). The build installs copies under the versioned names; use links instead.
	mkdir -p $(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp -a $(BUILD_STAGE)/qttools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/{qdbus,qtdiag,qtpaths} \
		$(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	$(LN_S) qdbus $(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/qdbus6
	$(LN_S) qtdiag $(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/qtdiag6
	$(LN_S) qtpaths $(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/qtpaths6

	# qdbusviewer (Widgets GUI) in its own deb, so qt6-tools stays command-line only. The desktop
	# file runs qdbusviewer6, the name Linux distributions install.
	mkdir -p $(BUILD_DIST)/qdbusviewer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,share}
	cp -a $(BUILD_STAGE)/qttools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/qdbusviewer \
		$(BUILD_DIST)/qdbusviewer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	$(LN_S) qdbusviewer $(BUILD_DIST)/qdbusviewer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/qdbusviewer6
	cp -a $(BUILD_STAGE)/qttools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/{applications,icons,metainfo} \
		$(BUILD_DIST)/qdbusviewer/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share

	# dev: headers + CMake/pkgconfig/metatypes/mkspecs; KWin only needs find_package(Qt6UiTools).
	for d in include lib/cmake lib/pkgconfig lib/metatypes lib/qt6/mkspecs lib/qt6/modules; do \
		if [ -e "$(BUILD_STAGE)/qttools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d" ]; then \
			mkdir -p $(BUILD_DIST)/qt6-tools-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$(dirname $$d); \
			cp -a $(BUILD_STAGE)/qttools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d \
				$(BUILD_DIST)/qt6-tools-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d; fi; \
	done

	$(call SIGN,qt6-tools,general.xml)
	# qtdiag creates an OpenGL context (EGL on ANGLE/Metal) for its OpenGL and RHI sections, so it
	# needs the GPU client entitlements; qdbus and qtpaths keep general.xml.
	$(LDID) -S$(BUILD_MISC)/entitlements/iosc-gpu-client-ent.xml \
		$(BUILD_DIST)/qt6-tools/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/qtdiag
	$(call SIGN,qdbusviewer,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,qt6-tools,DEB_QTTOOLS_V)
	$(call PACK,qt6-tools-dev,DEB_QTTOOLS_V)
	$(call PACK,qdbusviewer,DEB_QTTOOLS_V)
	rm -rf $(BUILD_DIST)/qt6-tools $(BUILD_DIST)/qt6-tools-dev $(BUILD_DIST)/qdbusviewer

.PHONY: qttools qttools-package
