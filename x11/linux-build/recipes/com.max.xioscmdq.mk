ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# XiosCmdQ: the SpringBoard tweak that lets Cmd+Q and Cmd+H reach the Xios desktop
# (tweaks/XiosCmdQ). com.max.xios depends on it as a package, and com.max.xios-package builds it first
# (the build rule only: the tweak's own -package rule makes its .deb).
#
# Plain C, built with the Theos toolchain like com.max.xios. That toolchain only makes the OLD arm64e
# ABI (caps 0x00, Dopamine's tweaks are USR00), so on a non-macOS host the package also depends on
# `oldabi` (ElleKit's OldABI.dylib), which lets such a dylib load. See AGENT_GUIDE.md section 14 for what
# else that restriction means: no ObjC syntax, Logos or NSLog in the tweak, and no SBS* calls on the main thread.

SUBPROJECTS               += com.max.xioscmdq
DEB_COM_MAX_XIOSCMDQ_V    ?= 0.2.1
COM_MAX_XIOSCMDQ_SRC      := $(XIOS_X11_DIR)/../tweaks/XiosCmdQ
COM_MAX_XIOSCMDQ_WORK     := $(BUILD_WORK)/com.max.xioscmdq
# Theos is assumed to be installed at $THEOS on the build host (also what bin/build.sh uses).
ifeq ($(THEOS),)
$(error THEOS is not set: com.max.xioscmdq is built with the Theos toolchain)
endif
COM_MAX_XIOSCMDQ_THEOS    := $(THEOS)
COM_MAX_XIOSCMDQ_TC       := $(COM_MAX_XIOSCMDQ_THEOS)/toolchain/linux/iphone
COM_MAX_XIOSCMDQ_SDK      := $(COM_MAX_XIOSCMDQ_THEOS)/sdks/iPhoneOS16.5.sdk
COM_MAX_XIOSCMDQ_DEST     := $(MEMO_PREFIX)/Library/MobileSubstrate/DynamicLibraries
ifneq ($(UNAME),Darwin)
XIOSCMDQ_EXTRA_DEPENDS    := , oldabi
else
XIOSCMDQ_EXTRA_DEPENDS    :=
endif

ifneq ($(wildcard $(COM_MAX_XIOSCMDQ_WORK)/.build_complete),)
com.max.xioscmdq:
	@echo "Using previously built com.max.xioscmdq."
else
com.max.xioscmdq:
	rm -rf $(COM_MAX_XIOSCMDQ_WORK)
	mkdir -p $(COM_MAX_XIOSCMDQ_WORK)
	for arch in arm64 arm64e; do \
		$(COM_MAX_XIOSCMDQ_TC)/bin/clang -target $$arch-apple-ios15.0 -isysroot $(COM_MAX_XIOSCMDQ_SDK) -O2 \
			-fno-objc-arc -dynamiclib -I$(COM_MAX_XIOSCMDQ_THEOS)/vendor/include -F$(COM_MAX_XIOSCMDQ_THEOS)/vendor/lib \
			-framework CoreFoundation -framework CydiaSubstrate -Wl,-rpath,$(MEMO_PREFIX)/Library/Frameworks \
			-install_name @rpath/XiosCmdQ.dylib \
			$(COM_MAX_XIOSCMDQ_SRC)/Tweak.c -o $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.$$arch.dylib || exit 1; \
		$(COM_MAX_XIOSCMDQ_TC)/bin/install_name_tool \
			-change /Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate \
			@rpath/CydiaSubstrate.framework/CydiaSubstrate $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.$$arch.dylib || exit 1; \
	done
	$(COM_MAX_XIOSCMDQ_TC)/bin/lipo -create $(COM_MAX_XIOSCMDQ_WORK)/XiosCmdQ.arm64.dylib \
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
