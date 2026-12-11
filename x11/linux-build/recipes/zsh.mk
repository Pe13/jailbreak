ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

ifeq (,$(findstring darwin,$(MEMO_TARGET)))
STRAPPROJECTS += zsh
else # ($(MEMO_TARGET),darwin-\*)
SUBPROJECTS   += zsh
endif # ($(MEMO_TARGET),darwin-\*)
ZSH_VERSION   := 5.9.2
DEB_ZSH_V     ?= $(ZSH_VERSION)+ios1
ZSH_SHA256    := 36fa734374b44783582cec09bcd67822e2f992c779ec1624ab5596df078d2f81

zsh-setup: setup
	# Xios: zsh.org moves old releases to pub/old (the old URL then gives a 404 page); SourceForge keeps them.
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://downloads.sourceforge.net/project/zsh/zsh/$(ZSH_VERSION)/zsh-$(ZSH_VERSION).tar.xz)
	$(call CHECKSUM_VERIFY,sha256,zsh-$(ZSH_VERSION).tar.xz,$(ZSH_SHA256))
	$(call EXTRACT_TAR,zsh-$(ZSH_VERSION).tar.xz,zsh-$(ZSH_VERSION),zsh)
	$(call DO_PATCH,zsh,zsh,-p1)
ifeq (,$(findstring darwin,$(MEMO_TARGET)))
# Xios: mmap works on iOS, but autoconf's mmap test cannot run when cross-compiling, so it
# said no and zsh/mapfile fell back to code that no longer builds in 5.9.2 (it calls the now
# static, three-argument readoutput()). With the right answer mapfile uses mmap, as on Linux.
ZSH_CONFIGURE_ARGS := --enable-etcdir=$(MEMO_PREFIX)/etc \
		ac_cv_func_mmap_fixed_mapped=yes \
		zsh_cv_path_utmpx=/var/run/utmpx \
		zsh_cv_path_utmp=no \
		LIBS="-L$(BUILD_BASE)/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib -liosexec"
else
ZSH_CONFIGURE_ARGS := --enable-etcdir=$(MEMO_PREFIX)/etc
endif

ifneq ($(wildcard $(BUILD_WORK)/zsh/.build_complete),)
zsh:
	@echo "Using previously built zsh."
else
zsh: zsh-setup pcre ncurses
	## So many flags are needed because zsh's configure script sucks! I also suck but it's cool.
	cd $(BUILD_WORK)/zsh && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--enable-fndir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/functions \
		--enable-scriptdir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/scripts \
		--enable-site-fndir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/site-functions \
		--enable-site-scriptdir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/site-scripts \
		--enable-runhelpdir=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/zsh/help \
		--enable-cap \
		--enable-pcre \
		--enable-multibyte \
		--enable-zsh-secure-free \
		--enable-unicode9 \
		--with-tcsetpgrp \
		--enable-function-subdirs \
		--disable-gdbm \
		zsh_cv_shared_environ=yes \
		zsh_cv_shared_tgetent=yes \
		zsh_cv_shared_tigetstr=yes \
		zsh_cv_sys_dynamic_clash_ok=yes \
		zsh_cv_sys_dynamic_execsyms=yes \
		zsh_cv_sys_dynamic_strip_lib=yes \
		zsh_cv_printf_has_lld=yes \
		zsh_cv_long_is_64_bit=yes \
		zsh_cv_getcwd_malloc=yes \
		zsh_cv_func_tgetent_accepts_null=yes \
		zsh_cv_func_realpath_accepts_null=yes \
		zsh_cv_c_broken_isprint=yes \
		zsh_cv_sys_elf=no \
		zsh_cv_rlimit_rss_is_as=yes \
		ac_cv_prog_PCRECONF="$(BUILD_STAGE)/pcre/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/pcre-config" \
		$(ZSH_CONFIGURE_ARGS)
	+$(MAKE) -C $(BUILD_WORK)/zsh \
		CPP="$(CPP) $(CPPFLAGS)"
	+$(MAKE) -C $(BUILD_WORK)/zsh install \
		DESTDIR="$(BUILD_STAGE)/zsh"
	rm -f $(BUILD_STAGE)/zsh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/zsh-$(ZSH_VERSION)
	# Xios: system zshrc with the editing keys (port patch 0001; x11/docs/handoff/keyboard.md item 7).
	mkdir -p $(BUILD_STAGE)/zsh/$(MEMO_PREFIX)/etc
	sed 's|/var/jb/etc/zshrc|$(MEMO_PREFIX)/etc/zshrc|' $(BUILD_WORK)/zsh/xios/zshrc > $(BUILD_STAGE)/zsh/$(MEMO_PREFIX)/etc/zshrc
	$(call AFTER_BUILD)
endif

zsh-package: zsh-stage
	# zsh.mk Package Structure
	rm -rf $(BUILD_DIST)/zsh
	mkdir -p $(BUILD_DIST)/zsh/$(MEMO_PREFIX){$(MEMO_SUB_PREFIX),/bin}

	# zsh.mk Prep zsh
	cp -a $(BUILD_STAGE)/zsh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/* $(BUILD_DIST)/zsh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	mkdir -p $(BUILD_DIST)/zsh/$(MEMO_PREFIX)/etc
	cp -a $(BUILD_STAGE)/zsh/$(MEMO_PREFIX)/etc/zshrc $(BUILD_DIST)/zsh/$(MEMO_PREFIX)/etc/zshrc
ifneq ($(MEMO_SUB_PREFIX),)
	$(LN_S) $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/zsh $(BUILD_DIST)/zsh/$(MEMO_PREFIX)/bin/zsh
endif

	# zsh.mk Sign
	$(call SIGN,zsh,general.xml)

	# zsh.mk Make .debs
	$(call PACK,zsh,DEB_ZSH_V)

	# zsh.mk Build cleanup
	rm -rf $(BUILD_DIST)/zsh

.PHONY: zsh zsh-package
