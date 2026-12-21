ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Override of the stock Procursus lua5.4 for the niri/PipeWire track: WirePlumber needs
# Lua >= 5.3 (LuaJIT does not qualify) and finds it through pkg-config. Changes from stock: the
# source is pinned by sha256 (the digest lua.org publishes), and a lua5.4.pc with a
# lua-5.4.pc alias is written into the stage and liblua5.4-dev (no lua.pc, so nothing that asks
# for any Lua starts picking this one). Debian names and the shared library are unchanged.
# io.popen runs the jailbreak's shell (patch 0001, xios-popen.h from xios-compat); stock
# Procursus's shared.patch builds the dylib.

SUBPROJECTS    += lua5.4
LUA5.4_VERSION := 5.4.9
DEB_LUA5.4_V   ?= $(LUA5.4_VERSION)+ios1
LUA5.4_SHA256  := 2335b6c582a52654f94612bf10d2f4672805d05329aa6568b1d8cd9e5c6fb8e6

lua5.4-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.lua.org/ftp/lua-$(LUA5.4_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,lua-$(LUA5.4_VERSION).tar.gz,$(LUA5.4_SHA256))
	$(call EXTRACT_TAR,lua-$(LUA5.4_VERSION).tar.gz,lua-$(LUA5.4_VERSION),lua5.4)
	$(call DO_PATCH,lua5.4,lua5.4,-p1)

ifneq ($(wildcard $(BUILD_WORK)/lua5.4/.build_complete),)
lua5.4:
	@echo "Using previously built lua5.4."
else
lua5.4: lua5.4-setup readline xios-compat
	+$(MAKE) -C $(BUILD_WORK)/lua5.4 macosx \
		CC="$(CC)" \
		MYCFLAGS="$(CFLAGS) -fPIC -DLUA_COMPAT_5_3 $(XIOS_SHELL_CFLAGS)" \
		MYLDFLAGS="$(LDFLAGS)" \
		MYLIBS="$(XIOS_SHELL_LIBS)" \
		AR="$(AR) rcu" \
		RANLIB="$(RANLIB)" \
		LUA_T="lua5.4" \
		LUAC_T="luac5.4" \
		LUA_A="liblua5.4.a" \
		LUAVER="5.4" \
		SOVER="0"
	+$(MAKE) -C $(BUILD_WORK)/lua5.4 install \
		INSTALL_TOP="$(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)" \
		INSTALL_INC="$(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/lua5.4" \
		INSTALL_MAN="$(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1" \
		TO_BIN="lua5.4 luac5.4" \
		TO_LIB="liblua5.4.a liblua5.4.0.dylib"
	mkdir -p $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig
	printf '%s\n' \
		'prefix=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)' \
		'libdir=$${prefix}/lib' \
		'includedir=$${prefix}/include/lua5.4' \
		'' \
		'Name: Lua' \
		'Description: An extensible extension language' \
		'Version: $(LUA5.4_VERSION)' \
		'Libs: -L$${libdir} -llua5.4' \
		'Cflags: -I$${includedir}' > $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/lua5.4.pc
	$(LN_S) lua5.4.pc $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig/lua-5.4.pc
	$(LN_S) liblua5.4.0.dylib $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/liblua5.4.dylib
	$(call AFTER_BUILD,copy)
endif

lua5.4-package: lua5.4-stage
	# lua5.4.mk Package Structure
	rm -rf $(BUILD_DIST)/{lua5.4,liblua5.4-{0,dev}}
	mkdir -p $(BUILD_DIST)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share \
		$(BUILD_DIST)/liblua5.4-{0,dev}/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

	# lua5.4.mk Prep lua5.4
	cp -a $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(INSTALL) -Dm644 $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/lua.1$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/lua5.4.1$(MEMO_MANPAGE_SUFFIX)
	$(INSTALL) -Dm644 $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/luac.1$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/luac5.4.1$(MEMO_MANPAGE_SUFFIX)

	# lua5.4.mk Prep liblua5.4-0
	$(INSTALL) -Dm755 $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/liblua5.4.0.dylib $(BUILD_DIST)/liblua5.4-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/liblua5.4.0.dylib
	$(LN_S) liblua5.4.0.dylib $(BUILD_DIST)/liblua5.4-0/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/liblua5.4.0.0.0.dylib

	# lua5.4.mk Prep liblua5.4-dev
	cp -a $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include $(BUILD_DIST)/liblua5.4-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	$(LN_S) liblua5.4.0.dylib $(BUILD_DIST)/liblua5.4-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/liblua5.4.dylib
	cp -a $(BUILD_STAGE)/lua5.4/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/pkgconfig $(BUILD_DIST)/liblua5.4-dev/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/

	# lua5.4.mk Sign
	$(call SIGN,lua5.4,general.xml)
	$(call SIGN,liblua5.4-0,general.xml)

	# lua5.4.mk Make .debs
	$(call PACK,lua5.4,DEB_LUA5.4_V)
	$(call PACK,liblua5.4-0,DEB_LUA5.4_V)
	$(call PACK,liblua5.4-dev,DEB_LUA5.4_V)

	# lua5.4.mk Build cleanup
	rm -rf $(BUILD_DIST)/{lua5.4,liblua5.4-{0,dev}}

.PHONY: lua5.4 lua5.4-package
