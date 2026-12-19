ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# ktexteditor.mk - KF6 TextEditor for KWrite. Text-to-speech and print UI
# are patched out until qtmultimedia/qtspeech and Qt iOS printing are ready
# (x11/ports/ktexteditor/patches).

SUBPROJECTS += ktexteditor
KTEXTEDITOR_VERSION = $(KF6_VERSION)
DEB_KTEXTEDITOR_V ?= $(KTEXTEDITOR_VERSION)+ios2

ktexteditor-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call KF6_URL,ktexteditor))
	$(call EXTRACT_TAR,ktexteditor-$(KF6_VERSION).tar.xz,ktexteditor-$(KF6_VERSION),ktexteditor)
	# Text-to-speech and print dialogs out (0001), std::pmr and views::keys out (0002).
	$(call DO_PATCH,ktexteditor,ktexteditor,-p1)
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)

ifneq ($(wildcard $(BUILD_WORK)/ktexteditor/.build_complete),)
ktexteditor:
	@echo "Using previously built ktexteditor."
else
ktexteditor: ktexteditor-setup ksyntaxhighlighting karchive kcodecs kcolorscheme kcompletion kconfigwidgets kio kparts sonnet
	rm -rf $(BUILD_WORK)/ktexteditor/build
	mkdir -p $(BUILD_WORK)/ktexteditor/build
	cd $(BUILD_WORK)/ktexteditor/build && cmake .. \
		-G Ninja \
		$(KF6_CMAKE_FLAGS) \
		-DENABLE_KAUTH=OFF \
		-DENABLE_PCH=OFF \
		-DBUILD_QCH=OFF \
		-DCMAKE_DISABLE_FIND_PACKAGE_EditorConfig=TRUE
	+ninja -C $(BUILD_WORK)/ktexteditor/build
	+DESTDIR="$(BUILD_STAGE)/ktexteditor" ninja -C $(BUILD_WORK)/ktexteditor/build install
	$(call AFTER_BUILD,copy)
endif

ktexteditor-package: ktexteditor-stage
	rm -rf $(BUILD_DIST)/kf6-texteditor $(BUILD_DIST)/kf6-texteditor-dev
	$(call KF6_COPY_RUNTIME,ktexteditor,kf6-texteditor)
	$(call KF6_COPY_DEV,ktexteditor,kf6-texteditor)
	$(call SIGN,kf6-texteditor,general.xml)
	$(call PACK,kf6-texteditor,DEB_KTEXTEDITOR_V)
	$(call PACK,kf6-texteditor-dev,DEB_KTEXTEDITOR_V)
	rm -rf $(BUILD_DIST)/kf6-texteditor $(BUILD_DIST)/kf6-texteditor-dev

.PHONY: ktexteditor ktexteditor-package
