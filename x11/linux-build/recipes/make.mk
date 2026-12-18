ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Xios: Procursus's recipe plus patch 0001: recipes run through the jailbreak's shell
# (rootless and roothide have no /bin/sh), also when a Makefile sets SHELL = /bin/sh (CMake's
# do), and $(SHELL) then names that shell. Rootless: $(MEMO_PREFIX)/bin/sh, fixed at build
# time; roothide: jbroot("/bin/sh") at run time; rootful: /bin/sh as upstream.
SUBPROJECTS  += make
MAKE_VERSION := 4.4.1
DEB_MAKE_V   ?= $(MAKE_VERSION)+ios3
ifneq (,$(findstring roothide,$(MEMO_TARGET)))
MAKE_SHELL_FLAGS = CPPFLAGS="$(XIOS_INTL_CPPFLAGS) $(CPPFLAGS) -DMAKE_DEFAULT_SHELL_JBROOT" LIBS="-lroothide"
else
MAKE_SHELL_FLAGS = CPPFLAGS="$(XIOS_INTL_CPPFLAGS) $(CPPFLAGS) -DMAKE_DEFAULT_SHELL='\"$(MEMO_PREFIX)/bin/sh\"'"
endif

make-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://ftpmirror.gnu.org/make/make-$(MAKE_VERSION).tar.gz{$(comma).sig})
	$(call PGP_VERIFY,make-$(MAKE_VERSION).tar.gz)
	$(call EXTRACT_TAR,make-$(MAKE_VERSION).tar.gz,make-$(MAKE_VERSION),make)
	$(call DO_PATCH,make,make,-p1)

ifneq ($(wildcard $(BUILD_WORK)/make/.build_complete),)
make:
	@echo "Using previously built make."
else
make: make-setup gettext xios-compat
	# XIOS_INTL_*: gettext's libintl8, not the GLib bridge (xios-compat.mk).
	cd $(BUILD_WORK)/make && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		$(MAKE_SHELL_FLAGS) \
		LDFLAGS="$(XIOS_INTL_LDFLAGS) $(LDFLAGS)" \
		--with-guile=no \
		--program-prefix="$(GNU_PREFIX)"
	+$(MAKE) -C $(BUILD_WORK)/make
	+$(MAKE) -C $(BUILD_WORK)/make install \
		DESTDIR="$(BUILD_STAGE)/make"
	$(call AFTER_BUILD)
endif

make-package: make-stage
	# make.mk Package Structure
	rm -rf $(BUILD_DIST)/make
	mkdir -p $(BUILD_DIST)/make/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,include,share/man/man1}

	# make.mk Prep make
	cp -a $(BUILD_STAGE)/make/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,include,share} $(BUILD_DIST)/make/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

ifneq (,$(findstring darwin,$(MEMO_TARGET)))
	mkdir -p $(BUILD_DIST)/make/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/gnubin
	for bin in $(BUILD_DIST)/make/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/*; do \
		$(LN_S) $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/$${bin##*/} $(BUILD_DIST)/make/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/gnubin/$$(echo $${bin##*/} | cut -c2-); \
	done
endif

	# make.mk Sign
	$(call SIGN,make,general.xml)

	# make.mk Make .debs
	$(call PACK,make,DEB_MAKE_V)

	# make.mk Build cleanup
	rm -rf $(BUILD_DIST)/make

.PHONY: make make-package
