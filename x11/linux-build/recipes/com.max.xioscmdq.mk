ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# XiosCmdQ: the SpringBoard tweak that lets Cmd+Q and Cmd+H reach the Xios desktop
# (tweaks/XiosCmdQ). com.max.xios depends on it as a package, and com.max.xios-package builds it first
# (the build rule only: the tweak's own -package rule makes its .deb).
#
# Plain C, built with the cross clang (upstream clang, cctools ld64), which makes the current arm64e
# ABI (USR00, like Dopamine's tweaks), so no `oldabi`. Theos's own clang 13 made the old ABI and needed
# ElleKit's OldABI.dylib (up to 0.3.0). Theos still provides substrate.h and the CydiaSubstrate stub.
# See AGENT_GUIDE.md section 14, and docs/ios-wiki/linking-and-dyld.md. No SBS* calls on the main thread.

SUBPROJECTS               += com.max.xioscmdq
DEB_COM_MAX_XIOSCMDQ_V    ?= 0.3.1
COM_MAX_XIOSCMDQ_SRC      := $(XIOS_X11_DIR)/../tweaks/XiosCmdQ
COM_MAX_XIOSCMDQ_WORK     := $(BUILD_WORK)/com.max.xioscmdq
# Theos is assumed to be installed at $THEOS on the build host (also what bin/build.sh uses), for its
# vendored substrate.h and CydiaSubstrate.framework.
ifeq ($(THEOS),)
$(error THEOS is not set: com.max.xioscmdq uses Theos's substrate.h and CydiaSubstrate stub)
endif
COM_MAX_XIOSCMDQ_THEOS    := $(THEOS)
COM_MAX_XIOSCMDQ_DEST     := $(MEMO_PREFIX)/Library/MobileSubstrate/DynamicLibraries
XIOSCMDQ_EXTRA_DEPENDS    :=

ifneq ($(wildcard $(COM_MAX_XIOSCMDQ_WORK)/.build_complete),)
com.max.xioscmdq:
	@echo "Using previously built com.max.xioscmdq."
else
com.max.xioscmdq:
	rm -rf $(COM_MAX_XIOSCMDQ_WORK)
	mkdir -p $(COM_MAX_XIOSCMDQ_WORK)
	for arch in arm64 arm64e; do \
		$(CC) -arch $$arch -isysroot $(TARGET_SYSROOT) $(PLATFORM_VERSION_MIN) -O2 \
			-fno-objc-arc -dynamiclib -I$(COM_MAX_XIOSCMDQ_THEOS)/vendor/include -F$(COM_MAX_XIOSCMDQ_THEOS)/vendor/lib \
			-framework CoreFoundation -framework CydiaSubstrate -Wl,-rpath,$(MEMO_PREFIX)/Library/Frameworks \
			-install_name @rpath/XiosCmdQ.dylib \
			$(COM_MAX_XIOSCMDQ_SRC)/Tweak.c -o $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.$$arch.dylib || exit 1; \
		$(I_N_T) \
			-change /Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate \
			@rpath/CydiaSubstrate.framework/CydiaSubstrate $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.$$arch.dylib || exit 1; \
	done
	$(LIPO) -create $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.arm64.dylib \
		$(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.arm64e.dylib -output $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.dylib
	$(call BUILD_DONE,$(COM_MAX_XIOSCMDQ_WORK))
endif

com.max.xioscmdq-package: com.max.xioscmdq
	rm -rf $(BUILD_DIST)/com.max.xioscmdq
	mkdir -p $(BUILD_DIST)/com.max.xioscmdq$(COM_MAX_XIOSCMDQ_DEST) $(BUILD_DIST)/com.max.xioscmdq/DEBIAN \
		$(BUILD_DIST)/../com.max.xioscmdq
	install -m 0755 $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.dylib $(BUILD_DIST)/com.max.xioscmdq$(COM_MAX_XIOSCMDQ_DEST)/XiosCmdQ.dylib
	$(LDID) -S $(BUILD_DIST)/com.max.xioscmdq$(COM_MAX_XIOSCMDQ_DEST)/XiosCmdQ.dylib
	install -m 0644 $(COM_MAX_XIOSCMDQ_SRC)/XiosCmdQ.plist $(BUILD_DIST)/com.max.xioscmdq$(COM_MAX_XIOSCMDQ_DEST)/XiosCmdQ.plist
	sed -e 's/@DEB_COM_MAX_XIOSCMDQ_V@/$(DEB_COM_MAX_XIOSCMDQ_V)/' -e 's/@DEB_ARCH@/$(DEB_ARCH)/' \
		-e 's/@XIOSCMDQ_EXTRA_DEPENDS@/$(XIOSCMDQ_EXTRA_DEPENDS)/' \
		$(BUILD_INFO)/com.max.xioscmdq.control > $(BUILD_DIST)/com.max.xioscmdq/DEBIAN/control
	$(call TOOLCHAIN_FIELD,$(COM_MAX_XIOSCMDQ_WORK),$(BUILD_DIST)/com.max.xioscmdq/DEBIAN/control)
	fakeroot dpkg-deb -Zzstd -b $(BUILD_DIST)/com.max.xioscmdq \
		$(BUILD_DIST)/../com.max.xioscmdq/com.max.xioscmdq_$(DEB_COM_MAX_XIOSCMDQ_V)_$(DEB_ARCH).deb
	rm -rf $(BUILD_DIST)/com.max.xioscmdq

.PHONY: com.max.xioscmdq com.max.xioscmdq-package
