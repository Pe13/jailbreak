ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Taken over from Procursus (1.35) to run commands through the jailbreak's shell: rootless has no
# /bin/sh (owner, 2026-12-18). Shim: xios-compat.mk; patch 0001.

STRAPPROJECTS += tar
TAR_VERSION   := 1.35
DEB_TAR_V     ?= $(TAR_VERSION)+ios1

ifeq ($(shell [ "$(CFVER_WHOLE)" -lt 1600 ] && echo 1),1)
TAR_CONFIGURE_ARGS += ac_cv_func_rpmatch=no
endif

ifneq (,$(findstring darwin,$(MEMO_TARGET)))
TAR_CONFIGURE_ARGS += --program-prefix=$(GNU_PREFIX)
endif

tar-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://ftpmirror.gnu.org/tar/tar-$(TAR_VERSION).tar.xz{$(comma).sig})
	$(call PGP_VERIFY,tar-$(TAR_VERSION).tar.xz)
	$(call EXTRACT_TAR,tar-$(TAR_VERSION).tar.xz,tar-$(TAR_VERSION),tar)
	$(call DO_PATCH,tar,tar,-p1)

ifneq ($(wildcard $(BUILD_WORK)/tar/.build_complete),)
tar:
	@echo "Using previously built tar."
else
ifneq (,$(findstring ramdisk,$(MEMO_TARGET)))
tar: tar-setup xios-compat
else
tar: tar-setup gettext xios-compat
endif
	# LIBS: tar_LDADD lacks libintl and libiconv (savannah bug 64441). Procursus patched Makefile.am for
	# that, which needs the exact automake the tarball was made with.
	cd $(BUILD_WORK)/tar && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		CPPFLAGS="$(XIOS_INTL_CPPFLAGS) $(CPPFLAGS) $(XIOS_SHELL_CFLAGS)" \
		LDFLAGS="$(XIOS_INTL_LDFLAGS) $(LDFLAGS)" \
		LIBS="-lintl -liconv $(XIOS_SHELL_LIBS)" \
		$(TAR_CONFIGURE_ARGS)
	+$(MAKE) -C $(BUILD_WORK)/tar
	+$(MAKE) -C $(BUILD_WORK)/tar install \
		DESTDIR=$(BUILD_STAGE)/tar
	$(call AFTER_BUILD)
endif

tar-package: tar-stage
	# tar.mk Package Structure
	rm -rf $(BUILD_DIST)/tar

	# tar.mk Prep tar
	cp -a $(BUILD_STAGE)/tar $(BUILD_DIST)
ifneq ($(MEMO_SUB_PREFIX),)
	mkdir -p $(BUILD_DIST)/tar/$(MEMO_PREFIX)/bin
	$(LN_S) $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/tar $(BUILD_DIST)/tar/$(MEMO_PREFIX)/bin/tar
endif
ifneq (,$(findstring darwin,$(MEMO_TARGET)))
	mkdir -p $(BUILD_DIST)/tar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/gnubin
	for bin in $(BUILD_DIST)/tar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/*; do \
		$(LN_S) $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/$${bin##*/} $(BUILD_DIST)/tar/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/gnubin/$$(echo $${bin##*/} | cut -c2-); \
	done
endif

	# tar.mk Sign
	$(call SIGN,tar,general.xml)

	# tar.mk Make .debs
	$(call PACK,tar,DEB_TAR_V)

	# tar.mk Build cleanup
	rm -rf $(BUILD_DIST)/tar

.PHONY: tar tar-package
