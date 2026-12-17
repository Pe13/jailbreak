ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

SUBPROJECTS    += okular
OKULAR_VERSION := 26.08.1
DEB_OKULAR_V   ?= $(OKULAR_VERSION)+ios3

okular-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://download.kde.org/stable/release-service/26.08.1/src/okular-$(OKULAR_VERSION).tar.xz)
	$(call EXTRACT_TAR,okular-$(OKULAR_VERSION).tar.xz,okular-$(OKULAR_VERSION),okular)
	$(call DO_PATCH,okular,okular,-p1)
	# Only tests use Qt6::Test (BUILD_TESTING=OFF). libQt6Test is staged now, so this could go; kept until a build checks it.
	sed -i 's/Core Test Widgets/Core Widgets/' $(BUILD_WORK)/okular/CMakeLists.txt
	sed -i 's/!defined(Q_OS_WIN) && !defined(Q_OS_OSX)/!defined(Q_OS_WIN) \&\& !defined(Q_OS_DARWIN)/g' \
		$(BUILD_WORK)/okular/shell/shell.cpp
	sed -i '/#include <QPrintDialog>/d;/#include <QPrintPreviewDialog>/d' \
		$(BUILD_WORK)/okular/core/document.cpp \
		$(BUILD_WORK)/okular/part/part.cpp
	perl -0777 -i -pe 's/void Part::slotPrint\(\)\n\{.*?\n\}\n\nvoid Part::setupPrint/void Part::slotPrint()\n{\n    if (m_cliPrintAndExit) {\n        exit(EXIT_FAILURE);\n    }\n}\n\nvoid Part::setupPrint/s' \
		$(BUILD_WORK)/okular/part/part.cpp
	$(call QT6_WRITE_IOSEXEC_FIXUP)
	$(call QT6_RM_SHADOW_HEADERS)

ifneq ($(wildcard $(BUILD_WORK)/okular/.build_complete),)
okular:
	@echo "Using previously built okular."
else
okular: okular-setup libtiff poppler-qt6 threadweaver karchive kbookmarks kcolorscheme kcompletion kconfigwidgets kcrash kiconthemes kio kparts ktextwidgets kwallet poppler
	mkdir -p $(BUILD_WORK)/okular/build
	cd $(BUILD_WORK)/okular/build && cmake .. \
		-G Ninja \
		$(KF6_CMAKE_FLAGS) \
		-DOKULAR_UI=desktop \
		-DUSE_DBUS=ON \
		-DFORCE_NOT_REQUIRED_DEPENDENCIES="KF6Wallet;KF6DocTools;Qt6Qml;KF6Purpose;Qt6TextToSpeech;Phonon4Qt6;TIFF;LibSpectre;KExiv2Qt6;CHM;LibZip;DjVuLibre;EPub;Discount;QMobipocket6" \
		-DCMAKE_DISABLE_FIND_PACKAGE_KF6DocTools=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_KF6Purpose=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_Qt6TextToSpeech=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_Phonon4Qt6=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_LibSpectre=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_KExiv2Qt6=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_DJVULIBRE=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_EPub=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_Discount=TRUE \
		-DCMAKE_DISABLE_FIND_PACKAGE_QMobipocket6=TRUE
	+ninja -C $(BUILD_WORK)/okular/build
	+DESTDIR="$(BUILD_STAGE)/okular" ninja -C $(BUILD_WORK)/okular/build install
	$(call AFTER_BUILD,copy)
endif

okular-package: okular-stage
	rm -rf $(BUILD_DIST)/okular
	mkdir -p $(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	for d in bin lib libexec share; do \
		if [ -e "$(BUILD_STAGE)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d" ]; then \
			mkdir -p "$(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$(dirname $$d)"; \
			cp -a "$(BUILD_STAGE)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d" \
				"$(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/$$d"; \
		fi; \
	done
	if [ -d "$(BUILD_STAGE)/okular/Applications/KDE/okular.app" ]; then \
		mkdir -p "$(BUILD_DIST)/okular$(MEMO_PREFIX)/Applications/KDE"; \
		cp -a "$(BUILD_STAGE)/okular/Applications/KDE/okular.app" \
			"$(BUILD_DIST)/okular$(MEMO_PREFIX)/Applications/KDE/okular.app"; \
	fi
	mkdir -p $(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	printf '%s\n' '#!/bin/sh' 'export QT_QPA_PLATFORM="$${QT_QPA_PLATFORM:-wayland}"' 'export QT_WAYLAND_DISABLE_WINDOWDECORATION="$${QT_WAYLAND_DISABLE_WINDOWDECORATION:-1}"' 'exec $(MEMO_PREFIX)/Applications/KDE/okular.app/okular "$$@"' \
		> $(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/okular
	chmod 0755 $(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/okular
	rm -rf $(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/doc \
		$(BUILD_DIST)/okular/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man
	$(call SIGN,okular,iosc-gpu-client-ent.xml,,,nogeneral)
	$(call PACK,okular,DEB_OKULAR_V)
	rm -rf $(BUILD_DIST)/okular

.PHONY: okular okular-package
