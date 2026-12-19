ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Plasma 6 ships this daemon as a sibling tarball to plasma-activities. Packaged
# separately so plasmashell can use the real DBus activity service instead of a
# first-light bypass.
# 6.7.5 builds unmodified. +ios1 was built from a stale Plasma 6.1 tree (no
# .xios-source), so the old kactivitymanagerd-ios-fixes.sh edits (KX11Extras
# guards, a hand-written KDirNotify emitter, a Boost include path) only ever
# applied to 6.1; 6.7.5 has no KX11Extras use, KIO installs kdirnotify.h, and
# find_package(Boost) gives the sysroot include. Translations are built again:
# ki18n_install(po) needs only gettext's msgfmt (pinned in KF6_CMAKE_FLAGS),
# not Qt Linguist.

SUBPROJECTS += kactivitymanagerd
KACTIVITYMANAGERD_VERSION = $(PLASMA_VERSION)
DEB_KACTIVITYMANAGERD_V ?= $(KACTIVITYMANAGERD_VERSION)+ios2

kactivitymanagerd-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),$(call PLASMA_URL,kactivitymanagerd))
	$(call EXTRACT_TAR,kactivitymanagerd-$(PLASMA_VERSION).tar.xz,kactivitymanagerd-$(PLASMA_VERSION),kactivitymanagerd)
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)

ifneq ($(wildcard $(BUILD_WORK)/kactivitymanagerd/.build_complete),)
kactivitymanagerd:
	@echo "Using previously built kactivitymanagerd."
else
# Depends on already-staged Qt/KF6/Plasma libraries from the KDE and Plasma
# waves. Boost is headers-only here and is installed by the build driver.
kactivitymanagerd: kactivitymanagerd-setup kcolorscheme kconfig kconfigwidgets kcoreaddons kcrash kdbusaddons kglobalaccel kguiaddons ki18n kio kservice kwidgetsaddons kwindowsystem kxmlgui qtbase
	rm -rf $(BUILD_WORK)/kactivitymanagerd/build
	mkdir -p $(BUILD_WORK)/kactivitymanagerd/build
	cd $(BUILD_WORK)/kactivitymanagerd/build && cmake .. \
		-G Ninja \
		$(KF6_CMAKE_FLAGS)
	+ninja -C $(BUILD_WORK)/kactivitymanagerd/build
	+DESTDIR="$(BUILD_STAGE)/kactivitymanagerd" ninja -C $(BUILD_WORK)/kactivitymanagerd/build install
	if [ -x "$(BUILD_STAGE)/kactivitymanagerd$(MEMO_PREFIX)/usr/libexec/kactivitymanagerd.app/kactivitymanagerd" ]; then \
		ln -sfn kactivitymanagerd.app/kactivitymanagerd \
			"$(BUILD_STAGE)/kactivitymanagerd$(MEMO_PREFIX)/usr/libexec/kactivitymanagerd"; \
	fi
	$(call AFTER_BUILD,copy)
endif

kactivitymanagerd-package: kactivitymanagerd-stage
	rm -rf $(BUILD_DIST)/kactivitymanagerd
	$(call KF6_COPY_RUNTIME,kactivitymanagerd,kactivitymanagerd)
	$(call SIGN,kactivitymanagerd,general.xml)
	$(call PACK,kactivitymanagerd,DEB_KACTIVITYMANAGERD_V)
	rm -rf $(BUILD_DIST)/kactivitymanagerd

.PHONY: kactivitymanagerd kactivitymanagerd-package
