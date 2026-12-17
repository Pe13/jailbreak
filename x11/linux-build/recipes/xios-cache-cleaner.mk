ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Empties the caches under the prefix when space is low, which iOS does only for app containers.
# One C file and its LaunchDaemon, in x11/packages/xios-cache-cleaner.

SUBPROJECTS                += xios-cache-cleaner
XIOS_CACHE_CLEANER_VERSION := 0.1.0
DEB_XIOS_CACHE_CLEANER_V   ?= $(XIOS_CACHE_CLEANER_VERSION)-1
XIOS_CACHE_CLEANER_SRC     := $(XIOS_X11_DIR)/packages/xios-cache-cleaner

ifneq ($(wildcard $(BUILD_WORK)/xios-cache-cleaner/.build_complete),)
xios-cache-cleaner:
	@echo "Using previously built xios-cache-cleaner."
else
xios-cache-cleaner:
	rm -rf $(BUILD_STAGE)/xios-cache-cleaner
	mkdir -p $(BUILD_WORK)/xios-cache-cleaner \
		$(BUILD_STAGE)/xios-cache-cleaner/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec \
		$(BUILD_STAGE)/xios-cache-cleaner/$(MEMO_PREFIX)/Library/LaunchDaemons
	$(CC) $(CFLAGS) -Wall -Wextra -DPREFIX='"$(MEMO_PREFIX)"' $(XIOS_CACHE_CLEANER_SRC)/xios-cache-cleaner.c $(LDFLAGS) -Wl,-rpath,$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		-o $(BUILD_STAGE)/xios-cache-cleaner/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/xios-cache-cleaner
	sed 's|@PREFIX@|$(MEMO_PREFIX)|' $(XIOS_CACHE_CLEANER_SRC)/com.max.xios.cache-cleaner.plist.in \
		> $(BUILD_STAGE)/xios-cache-cleaner/$(MEMO_PREFIX)/Library/LaunchDaemons/com.max.xios.cache-cleaner.plist
	$(call BUILD_DONE,$(BUILD_WORK)/xios-cache-cleaner)
endif

xios-cache-cleaner-package: xios-cache-cleaner-stage
	rm -rf $(BUILD_DIST)/xios-cache-cleaner
	mkdir -p $(BUILD_DIST)/xios-cache-cleaner
	cp -a $(BUILD_STAGE)/xios-cache-cleaner/. $(BUILD_DIST)/xios-cache-cleaner/
	$(call SIGN,xios-cache-cleaner,general.xml)
	$(call PACK,xios-cache-cleaner,DEB_XIOS_CACHE_CLEANER_V)
	rm -rf $(BUILD_DIST)/xios-cache-cleaner

.PHONY: xios-cache-cleaner xios-cache-cleaner-package
