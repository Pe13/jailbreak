ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Taken over from Procursus (2.71) because its scripts start /opt/procursus/bin/perl (owner, 2026-12-18).

SUBPROJECTS       += autoconf
AUTOCONF_VERSION  := 2.73
DEB_AUTOCONF_V    ?= $(AUTOCONF_VERSION)+ios1

autoconf-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://ftpmirror.gnu.org/autoconf/autoconf-$(AUTOCONF_VERSION).tar.gz{$(comma).sig})
	$(call PGP_VERIFY,autoconf-$(AUTOCONF_VERSION).tar.gz)
	$(call EXTRACT_TAR,autoconf-$(AUTOCONF_VERSION).tar.gz,autoconf-$(AUTOCONF_VERSION),autoconf)
	sed -i 's/libtoolize/glibtoolize/g' $(BUILD_WORK)/autoconf/bin/autoreconf.in
	sed -i 's/libtoolize/glibtoolize/g' $(BUILD_WORK)/autoconf/man/autoreconf.1

ifneq ($(wildcard $(BUILD_WORK)/autoconf/.build_complete),)
autoconf:
	@echo "Using previously built autoconf."
else
autoconf: autoconf-setup
	# M4 by name, for the same reason as perl below.
	cd $(BUILD_WORK)/autoconf && PERL="$(shell command -v perl)" ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		ac_cv_path_M4=m4 \
		ac_cv_prog_TEST_EMACS=no
	+$(MAKE) -C $(BUILD_WORK)/autoconf
	+$(MAKE) -C $(BUILD_WORK)/autoconf install \
		DESTDIR=$(BUILD_STAGE)/autoconf
	# configure finds this machine's perl, which the build needs; the iPad's is in the prefix.
	sed -i "s|$$(command -v perl)|$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/perl|g" $(BUILD_STAGE)/autoconf/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/*
	! grep -rlE '/opt/procursus|[^b]/usr/bin/perl' $(BUILD_STAGE)/autoconf/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	$(call AFTER_BUILD,copy)
endif
autoconf-package: autoconf-stage
	# autoconf.mk Package Structure
	rm -rf $(BUILD_DIST)/autoconf

	# autoconf.mk Prep autoconf
	cp -a $(BUILD_STAGE)/autoconf $(BUILD_DIST)

	# autoconf.mk Sign
	$(call SIGN,autoconf,general.xml)

	# autoconf.mk Make .debs
	$(call PACK,autoconf,DEB_AUTOCONF_V)

	# autoconf.mk Build cleanup
	rm -rf $(BUILD_DIST)/autoconf

.PHONY: autoconf autoconf-package
