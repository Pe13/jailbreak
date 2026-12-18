ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Taken over from Procursus (4.9) to run commands through the jailbreak's shell: rootless has no
# /bin/sh (owner, 2026-12-18). Shim: xios-compat.mk; patch 0001.

ifneq (,$(findstring darwin,$(MEMO_TARGET)))
SED_CONFIGURE_ARGS := --program-prefix=$(GNU_PREFIX)
endif

ifeq (,$(findstring darwin,$(MEMO_TARGET)))
STRAPPROJECTS += sed
else # ($(MEMO_TARGET),darwin-\*)
SUBPROJECTS   += sed
endif # ($(MEMO_TARGET),darwin-\*)
SED_VERSION   := 4.10
DEB_SED_V     ?= $(SED_VERSION)+ios1

sed-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://ftpmirror.gnu.org/sed/sed-$(SED_VERSION).tar.xz{$(comma).sig})
	$(call PGP_VERIFY,sed-$(SED_VERSION).tar.xz)
	$(call EXTRACT_TAR,sed-$(SED_VERSION).tar.xz,sed-$(SED_VERSION),sed)
	$(call DO_PATCH,sed,sed,-p1)

ifneq ($(wildcard $(BUILD_WORK)/sed/.build_complete),)
sed:
	@echo "Using previously built sed."
else
sed: sed-setup gettext xios-compat
	cd $(BUILD_WORK)/sed && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		CPPFLAGS="$(XIOS_INTL_CPPFLAGS) $(CPPFLAGS) $(XIOS_SHELL_CFLAGS)" \
		LDFLAGS="$(XIOS_INTL_LDFLAGS) $(LDFLAGS)" \
		LIBS="$(XIOS_SHELL_LIBS)" \
		--disable-dependency-tracking \
		$(SED_CONFIGURE_ARGS)
	# A cross build can't run sed for help2man and replaces the tarball's man page with a stub.
	cp $(BUILD_WORK)/sed/doc/sed.1 $(BUILD_WORK)/sed/doc/sed.1.dist
	+$(MAKE) -C $(BUILD_WORK)/sed
	+$(MAKE) -C $(BUILD_WORK)/sed install \
		DESTDIR=$(BUILD_STAGE)/sed
	install -m 0644 $(BUILD_WORK)/sed/doc/sed.1.dist $(BUILD_STAGE)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/$(GNU_PREFIX)sed.1
	$(call AFTER_BUILD)
endif

sed-package: sed-stage
	# sed.mk Package Structure
	rm -rf $(BUILD_DIST)/sed
	mkdir -p $(BUILD_DIST)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man

	# sed.mk Prep sed
	cp -a $(BUILD_STAGE)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1 $(BUILD_DIST)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man
ifneq (,$(findstring darwin,$(MEMO_TARGET)))
	mkdir -p $(BUILD_DIST)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/gnubin
	for bin in $(BUILD_DIST)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/*; do \
		$(LN_S) $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/$${bin##*/} $(BUILD_DIST)/sed/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/gnubin/$$(echo $${bin##*/} | cut -c2-); \
	done
endif

	# sed.mk Sign
	$(call SIGN,sed,general.xml)

	# sed.mk Make .debs
	$(call PACK,sed,DEB_SED_V)

	# sed.mk Build cleanup
	rm -rf $(BUILD_DIST)/sed

.PHONY: sed sed-package
