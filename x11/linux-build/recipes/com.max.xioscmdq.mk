ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# XiosCmdQ: the SpringBoard tweak that lets Cmd+Q and Cmd+H reach the Xios desktop
# (tweaks/XiosCmdQ). com.max.xios depends on it as a package, and com.max.xios-package builds it first
# (the build rule only: the tweak's own -package rule makes its .deb).
#
# A Theos project, built with Theos's own make (xios-theos.mk, which also checks its toolchain).
# See AGENT_GUIDE.md section 14, and docs/ios-wiki/linking-and-dyld.md. No SBS* calls on the main thread.

SUBPROJECTS               += com.max.xioscmdq
DEB_COM_MAX_XIOSCMDQ_V    ?= 0.3.2
COM_MAX_XIOSCMDQ_SRC      := $(XIOS_X11_DIR)/../tweaks/XiosCmdQ
COM_MAX_XIOSCMDQ_WORK     := $(BUILD_WORK)/com.max.xioscmdq
XIOSCMDQ_EXTRA_DEPENDS    :=

ifneq ($(wildcard $(COM_MAX_XIOSCMDQ_WORK)/.build_complete),)
com.max.xioscmdq:
	@echo "Using previously built com.max.xioscmdq."
else
com.max.xioscmdq:
	$(call XIOS_THEOS_STAGE,$(COM_MAX_XIOSCMDQ_SRC),$(COM_MAX_XIOSCMDQ_WORK))
	$(call BUILD_DONE,$(COM_MAX_XIOSCMDQ_WORK))
endif

com.max.xioscmdq-package: com.max.xioscmdq
	rm -rf $(BUILD_DIST)/com.max.xioscmdq
	mkdir -p $(BUILD_DIST)/com.max.xioscmdq$(MEMO_PREFIX) $(BUILD_DIST)/com.max.xioscmdq/DEBIAN \
		$(BUILD_DIST)/../com.max.xioscmdq
	cp -a $(COM_MAX_XIOSCMDQ_WORK)/stage/Library $(BUILD_DIST)/com.max.xioscmdq$(MEMO_PREFIX)/
	sed -e 's/@DEB_COM_MAX_XIOSCMDQ_V@/$(DEB_COM_MAX_XIOSCMDQ_V)/' -e 's/@DEB_ARCH@/$(DEB_ARCH)/' \
		-e 's/@XIOSCMDQ_EXTRA_DEPENDS@/$(XIOSCMDQ_EXTRA_DEPENDS)/' \
		$(BUILD_INFO)/com.max.xioscmdq.control > $(BUILD_DIST)/com.max.xioscmdq/DEBIAN/control
	$(call TOOLCHAIN_FIELD,$(COM_MAX_XIOSCMDQ_WORK),$(BUILD_DIST)/com.max.xioscmdq/DEBIAN/control)
	fakeroot dpkg-deb -Zzstd -b $(BUILD_DIST)/com.max.xioscmdq \
		$(BUILD_DIST)/../com.max.xioscmdq/com.max.xioscmdq_$(DEB_COM_MAX_XIOSCMDQ_V)_$(DEB_ARCH).deb
	rm -rf $(BUILD_DIST)/com.max.xioscmdq

.PHONY: com.max.xioscmdq com.max.xioscmdq-package
