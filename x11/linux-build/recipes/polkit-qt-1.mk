ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# polkit-qt-1.mk - Qt6 bindings for polkit (PolkitQt6-1-Core/-Gui/-Agent).
#
# Required by polkit-kde-agent-1 (find_package(PolkitQt6-1 REQUIRED 0.103.0)).
# Links the library-only polkit build (polkit.mk: libpolkit-gobject-1 and
# libpolkit-agent-1); there is no polkitd on device, so these bindings make
# the API available to clients rather than providing working authorization.

SUBPROJECTS += polkit-qt-1
POLKITQT1_VERSION := 0.200.0
DEB_POLKITQT1_V   ?= $(POLKITQT1_VERSION)+ios1

polkit-qt-1-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://download.kde.org/stable/polkit-qt-1/polkit-qt-1-$(POLKITQT1_VERSION).tar.xz)
	$(call EXTRACT_TAR,polkit-qt-1-$(POLKITQT1_VERSION).tar.xz,polkit-qt-1-$(POLKITQT1_VERSION),polkit-qt-1)
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)

ifneq ($(wildcard $(BUILD_WORK)/polkit-qt-1/.build_complete),)
polkit-qt-1:
	@echo "Using previously built polkit-qt-1."
else
polkit-qt-1: polkit-qt-1-setup polkit
	rm -rf $(BUILD_WORK)/polkit-qt-1/build
	mkdir -p $(BUILD_WORK)/polkit-qt-1/build
	cd $(BUILD_WORK)/polkit-qt-1/build && cmake .. \
		-G Ninja \
		$(KF6_CMAKE_FLAGS) \
		-DQT_MAJOR_VERSION=6 \
		-DBUILD_EXAMPLES=OFF \
		-DBUILD_TEST=OFF \
		-DBUILD_TESTING=OFF
	+ninja -C $(BUILD_WORK)/polkit-qt-1/build
	+DESTDIR="$(BUILD_STAGE)/polkit-qt-1" ninja -C $(BUILD_WORK)/polkit-qt-1/build install
	$(call AFTER_BUILD,copy)
endif

polkit-qt-1-package: polkit-qt-1-stage
	rm -rf $(BUILD_DIST)/polkit-qt6-1 $(BUILD_DIST)/polkit-qt6-1-dev
	$(call KF6_COPY_RUNTIME,polkit-qt-1,polkit-qt6-1)
	$(call KF6_COPY_DEV,polkit-qt-1,polkit-qt6-1)
	$(call SIGN,polkit-qt6-1,general.xml)
	$(call SIGN,polkit-qt6-1-dev,general.xml)
	$(call PACK,polkit-qt6-1,DEB_POLKITQT1_V)
	$(call PACK,polkit-qt6-1-dev,DEB_POLKITQT1_V)
	rm -rf $(BUILD_DIST)/polkit-qt6-1 $(BUILD_DIST)/polkit-qt6-1-dev

.PHONY: polkit-qt-1 polkit-qt-1-package
