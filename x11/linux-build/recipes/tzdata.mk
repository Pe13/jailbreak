ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# IANA's time zone database in the text form libc++ reads (tzdata.zi, leap-seconds.list), for
# libc++experimental1's std::chrono time zones (libcxx-experimental.mk; owner, 2026-12-13).
#   - iOS's time zone updates ship tzdata.zi (/usr/share/zoneinfo -> /var/db/timezone/zoneinfo
#     -> tz/<version>/zoneinfo), but the OS image's copy (/usr/share/zoneinfo.default, 2022a on
#     iOS 16.6) does not, so a device that never had an update would have no database. This is
#     the fallback: libc++experimental reads the newer of the two copies.
#   - tzdata.zi is made as IANA's Makefile makes it (zishrink.awk, the "main" data form); no
#     compiled zoneinfo files, which iOS has.
#   - In <prefix>/usr/share/zoneinfo, not /usr/share/zoneinfo (Apple's).

SUBPROJECTS      += tzdata
TZDATA_VERSION   := 2026f
TZDATA_SHA256    := 01b4a91cec5167ed48c11e8ab78f2048cead78ce94b0cafcad0ae8c5a3044d3d
DEB_TZDATA_V     ?= $(TZDATA_VERSION)+ios1

TZDATA_WORK      := $(BUILD_WORK)/tzdata
TZDATA_DIR       := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zoneinfo

tzdata-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://data.iana.org/time-zones/releases/tzdata$(TZDATA_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,tzdata$(TZDATA_VERSION).tar.gz,$(TZDATA_SHA256))
	# The archive has no top directory.
	if [ ! -f $(TZDATA_WORK)/version ]; then \
		mkdir -p $(TZDATA_WORK) && tar -xzf $(BUILD_SOURCE)/tzdata$(TZDATA_VERSION).tar.gz -C $(TZDATA_WORK); \
	fi

ifneq ($(wildcard $(TZDATA_WORK)/.build_complete),)
tzdata:
	@echo "Using previously built tzdata."
else
tzdata: tzdata-setup
	# VERSION_DEPS lists the tz code, which the data archive doesn't have.
	unset CC CXX LD CFLAGS CPPFLAGS CXXFLAGS LDFLAGS; \
	cd $(TZDATA_WORK) && $(MAKE) VERSION_DEPS= tzdata.zi
	grep -q '^# version $(TZDATA_VERSION)$$' $(TZDATA_WORK)/tzdata.zi
	rm -rf $(BUILD_STAGE)/tzdata
	mkdir -p $(BUILD_STAGE)/tzdata$(TZDATA_DIR)
	install -m 0644 $(TZDATA_WORK)/tzdata.zi $(TZDATA_WORK)/leap-seconds.list $(BUILD_STAGE)/tzdata$(TZDATA_DIR)/
	touch $(TZDATA_WORK)/.build_complete
	$(call AFTER_BUILD)
endif

tzdata-package: tzdata
	# tzdata.mk Package Structure
	rm -rf $(BUILD_DIST)/tzdata
	cp -a $(BUILD_STAGE)/tzdata $(BUILD_DIST)/tzdata

	# tzdata.mk Make .debs
	$(call PACK,tzdata,DEB_TZDATA_V)

	# tzdata.mk Build cleanup
	rm -rf $(BUILD_DIST)/tzdata

.PHONY: tzdata tzdata-package
