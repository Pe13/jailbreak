ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Taken over from Procursus (9.0.1000) for security fixes (owner, 2026-12-16).

SUBPROJECTS += vim
# Per homebrew, vim should only be updated every 50 releases on multiples of 50
VIM_VERSION := 9.2.1584
DEB_VIM_V   ?= $(VIM_VERSION)+ios1

vim-setup: setup
	$(call GITHUB_ARCHIVE,vim,vim,$(VIM_VERSION),v$(VIM_VERSION))
	$(call EXTRACT_TAR,vim-$(VIM_VERSION).tar.gz,vim-$(VIM_VERSION),vim)
	# libiosexec.h renames execvp to ie_execvp, so vim's own declaration conflicts with it.
	sed -i '/^extern int\texecvp(/d' $(BUILD_WORK)/vim/src/osdef1.h.in
	$(call DO_PATCH,vim,vim,-p1)

ifneq ($(wildcard $(BUILD_WORK)/vim/.build_complete),)
vim:
	@echo "Using previously built vim."
else
vim: .SHELLFLAGS=-O extglob -c
vim: vim-setup ncurses gettext libsodium libiosexec zlib wayland cairo pango glib2.0 harfbuzz libpixman libgtkintl python3.14 lua5.4
	sed -i 's/AC_TRY_LINK(\[]/AC_TRY_LINK(\[#include <termcap.h>]/g' $(BUILD_WORK)/vim/src/configure.ac # This is so stupid, I cannot believe this is necessary.
	cd $(BUILD_WORK)/vim/src && autoconf -f
	# :python3 and :lua, loaded on first use, so vim runs without either package. configure would
	# ask the interpreters of this machine: the answers for the iPad's are given. The libraries
	# are named by full path, since dlopen doesn't search the jailbreak's lib.
	cd $(BUILD_WORK)/vim && ./configure -C \
		--enable-python3interp=dynamic \
		vi_cv_path_python3=$$(command -v python3.14) \
		vi_cv_var_python3_version=3.14 \
		vi_cv_var_python3_abiflags= \
		vi_cv_path_python3_pfx=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX) \
		vi_cv_path_python3_epfx=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX) \
		vi_cv_path_python3_include=$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/python3.14 \
		vi_cv_path_python3_platinclude=$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/python3.14 \
		vi_cv_path_python3_conf=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/python3.14 \
		vi_cv_path_python3_plibs= \
		vi_cv_dll_name_python3=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libpython3.14.dylib \
		--enable-luainterp=dynamic \
		--with-lua-prefix=$(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX) \
		vi_cv_path_plain_lua=lua \
		vi_cv_version_plain_lua=5.4 \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--enable-gui=no \
		--with-tlib=ncursesw \
		--without-x \
		--disable-darwin \
		vim_cv_toupper_broken=no \
		vim_cv_terminfo=yes \
		vim_cv_tgetent=zero \
		vim_cv_tty_group=4 \
		vim_cv_tty_mode=0620 \
		vim_cv_getcwd_broken=no \
		vim_cv_stat_ignores_slash=no \
		vim_cv_memmove_handles_overlap=yes
	sed -i -E 's|(DYNAMIC_LUA_DLL=\\*")[^"\\]*|\1$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/liblua5.4.0.dylib|' $(BUILD_WORK)/vim/src/auto/config.mk
	grep -q 'DYNAMIC_LUA_DLL=.*$(MEMO_PREFIX)' $(BUILD_WORK)/vim/src/auto/config.mk
	+$(MAKE) -C $(BUILD_WORK)/vim
	mkdir -p $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	+$(MAKE) -C $(BUILD_WORK)/vim install \
		DESTDIR="$(BUILD_STAGE)/vim"
	rm -f $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/!(vim|vimtutor|xxd)
	mv $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/vim $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/vim.basic
	rm -rf $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/*{ISO*,UTF*,KOI*}
	find $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man -type f ! -name "vim.1" ! -name "vimtutor.1" ! -name "xxd.1" -delete
	find $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man -type l -delete
	$(call AFTER_BUILD)
endif
vim-package: vim-stage
	# vim.mk Package Structure
	rm -rf $(BUILD_DIST)/{vim,xxd}
	mkdir -p $(BUILD_DIST)/{vim,xxd}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,share}

	# vim.mk Prep vim
	cp -a $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/vim{.basic,tutor} $(BUILD_DIST)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp -a $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/{vim,man} $(BUILD_DIST)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	find $(BUILD_DIST)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man -type f -name "xxd.1$(MEMO_MANPAGE_SUFFIX)" -delete

	# vim.mk Prep xxd
	cp -a $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xxd $(BUILD_DIST)/xxd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp -a $(BUILD_STAGE)/vim/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man $(BUILD_DIST)/xxd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	find $(BUILD_DIST)/xxd/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man -type f ! -name "xxd.1$(MEMO_MANPAGE_SUFFIX)" -delete

	# vim.mk Sign
	$(call SIGN,vim,general.xml)
	$(call SIGN,xxd,general.xml)

	# vim.mk Make .debs
	$(call PACK,vim,DEB_VIM_V)
	$(call PACK,xxd,DEB_VIM_V)

	# vim.mk Build cleanup
	rm -rf $(BUILD_DIST)/{vim,xxd}

.PHONY: vim vim-package
