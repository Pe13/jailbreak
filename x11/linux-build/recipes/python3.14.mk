ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Python 3.14 for the iPad (owner, 2026-11-27: bump from Procursus's 3.9.9; 3.14 over 3.15
# because this machine's python3.14 is the build Python a cross build needs). Built beside
# 3.9 as python3.14 / libpython3.14 / libpython3.14-dev; Procursus's python3 package (the
# python3 command) still points at 3.9 until the C extensions built for 3.9 are rebuilt.
#   - 3.12 dropped setup.py and distutils, and 3.14's configure cross-builds for
#     aarch64-apple-darwin by itself, so Procursus's python3.mk seds and its distutils and
#     sysconfig Debian-layout patches are gone. What is kept: lib/python3/dist-packages on
#     sys.path (0001, where Procursus packages put modules) and the ctypes library
#     fallback to the prefix (0002).
#   - expat and libmpdec are Python's bundled copies; _scproxy is built (SystemConfiguration
#     works on iOS: ios-wiki/libsystem-and-frameworks.md).
#   - Thin LTO: needs the ld64 with libLTO that x11/tools/install-cctools-lto.sh makes the
#     default (cctools-port's own skips bitcode objects, "unknown-unsupported file format").
#   - build_base has a FreeBSD-style libutil.h, which posixmodule.c would include instead of
#     Apple's util.h (openpty, forkpty, login_tty undeclared): configure is told it isn't there.

SUBPROJECTS          += python3.14
PYTHON314_MAJOR_V    := 3.14
PYTHON314_VERSION    := $(PYTHON314_MAJOR_V).11
DEB_PYTHON314_V      ?= $(PYTHON314_VERSION)+ios2
# The python3 package: only the unversioned commands (update-alternatives, in its postinst).
DEB_PYTHON3_V        ?= $(PYTHON314_VERSION)+ios2
PYTHON314_WORK       := $(BUILD_WORK)/python3.14
PYTHON314_PREFIX     := $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)

python3.14-setup: setup
	@command -v python$(PYTHON314_MAJOR_V) >/dev/null || { echo "Missing python$(PYTHON314_MAJOR_V) on this machine (the build Python)"; exit 1; }
	@$(GNU_HOST_TRIPLE)-ld -v 2>&1 | grep -q 'LTO support' || { echo "$(GNU_HOST_TRIPLE)-ld has no LTO support: run x11/tools/install-cctools-lto.sh"; exit 1; }
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://www.python.org/ftp/python/$(PYTHON314_VERSION)/Python-$(PYTHON314_VERSION).tar.xz)
	$(call EXTRACT_TAR,Python-$(PYTHON314_VERSION).tar.xz,Python-$(PYTHON314_VERSION),python3.14)
	$(call DO_PATCH,python3.14,python3.14,-p1)

ifneq ($(wildcard $(PYTHON314_WORK)/.build_complete),)
python3.14:
	@echo "Using previously built python3.14."
else
python3.14: python3.14-setup gettext xios-compat libffi ncurses readline xz openssl libgdbm libxcrypt zstd sqlite3 zlib
	# MACOSX_DEPLOYMENT_TARGET empty, not configure's guess from the build machine's sw_vers (absent here: it
	# became "."). setuptools hands this value to the compiler as $$MACOSX_DEPLOYMENT_TARGET when it builds C
	# extensions, and with any value the iPad's clang compiles for macOS, which iOS won't load; "." also broke
	# every wheel build (ValueError in setuptools' macOS tag code). Empty: sysconfig.get_platform() is
	# darwin-<kernel>-<machine> and extensions are built for iOS.
	# XIOS_INTL_*: gettext's libintl8, not the GLib bridge (xios-compat.mk).
	# ac_cv_*textdomain*: libintl8 exports only libintl_textdomain() and the like (its header maps
	# the names), which configure's link tests don't find.
	cd $(PYTHON314_WORK) && MACOSX_DEPLOYMENT_TARGET= ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		CPPFLAGS="$(XIOS_INTL_CPPFLAGS) $(CPPFLAGS)" \
		LDFLAGS="$(XIOS_INTL_LDFLAGS) $(LDFLAGS)" \
		--with-build-python=$$(command -v python$(PYTHON314_MAJOR_V)) \
		--enable-ipv6 \
		--enable-shared \
		--without-ensurepip \
		--with-system-ffi \
		--without-system-expat \
		--without-system-libmpdec \
		--with-lto=thin \
		ac_cv_file__dev_ptmx=no \
		ac_cv_file__dev_ptc=no \
		ac_cv_func_sendfile=no \
		ax_cv_c_float_words_bigendian=no \
		ac_cv_working_tzset=yes \
		ac_cv_header_libutil_h=no \
		ac_cv_lib_intl_textdomain=yes \
		ac_cv_func_bind_textdomain_codeset=yes
	+$(MAKE) -C $(PYTHON314_WORK)
	+$(MAKE) -C $(PYTHON314_WORK) install DESTDIR=$(BUILD_STAGE)/python3.14
	# Only the versioned commands and man page: the plain ones belong to the python3 package.
	# No static libpython: with LTO it is LLVM 23 bitcode, which the iPad's clang 21 can't read.
	cd $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX) && \
		find bin share/man/man1 -mindepth 1 -maxdepth 1 ! -name '*$(PYTHON314_MAJOR_V)*' -delete && \
		rm -f lib/pkgconfig/python3.pc lib/pkgconfig/python3-embed.pc && \
		rm -f lib/python$(PYTHON314_MAJOR_V)/config-$(PYTHON314_MAJOR_V)-*/libpython$(PYTHON314_MAJOR_V).a && \
		find lib/python$(PYTHON314_MAJOR_V) -name __pycache__ -prune -exec rm -rf {} +
	# The build settings pip and python3.14-config hand to C extensions built on the iPad:
	# no cross compiler, SDK or build_base paths (clang-21 there defaults to the Theos SDK;
	# Procursus's 3.9 shipped a hand-written _sysconfigdata for the same reason).
	cd $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX) && for f in bin/python$(PYTHON314_MAJOR_V)-config \
			lib/python$(PYTHON314_MAJOR_V)/_sysconfigdata_*.py lib/python$(PYTHON314_MAJOR_V)/_sysconfig_vars_*.json \
			lib/python$(PYTHON314_MAJOR_V)/config-$(PYTHON314_MAJOR_V)-*/Makefile lib/pkgconfig/*.pc; do \
		sed -i -E -e 's#-[IL]$(BUILD_STAGE)/gettext[^ "'"'"']*##g' -e 's#-isysroot +$(TARGET_SYSROOT)##g' -e 's#-(isystem|I) *$(TARGET_SYSROOT)[^ "'"'"']*##g' \
			-e 's#$(BUILD_BASE)##g' -e 's#$(BUILD_WORK)/python3.14#$(PYTHON314_PREFIX)/lib/python$(PYTHON314_MAJOR_V)#g' \
			-e 's# *--ld-path=[^ "'"'"']*##g' -e 's#$(GNU_HOST_TRIPLE)-##g' -e 's#$(HOME)/[^ "'"'"':]*##g' $$f; \
	done; \
	! grep -lI -e '$(HOME)' bin/python$(PYTHON314_MAJOR_V)-config lib/python$(PYTHON314_MAJOR_V)/_sysconfig* lib/python$(PYTHON314_MAJOR_V)/config-*/Makefile
	mkdir -p $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX)/lib/python$(PYTHON314_MAJOR_V)/site-packages
	$(call AFTER_BUILD,copy)
endif

python3.14-package: python3.14
	# python3.14.mk Package Structure
	rm -rf $(BUILD_DIST)/{python,libpython}$(PYTHON314_MAJOR_V){,-dev}
	mkdir -p $(BUILD_DIST)/python$(PYTHON314_MAJOR_V)$(PYTHON314_PREFIX) \
		$(BUILD_DIST)/libpython$(PYTHON314_MAJOR_V)$(PYTHON314_PREFIX)/lib \
		$(BUILD_DIST)/libpython$(PYTHON314_MAJOR_V)-dev$(PYTHON314_PREFIX)/lib

	# python3.14.mk Prep python3.14 (the commands)
	cp -a $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX)/{bin,share} $(BUILD_DIST)/python$(PYTHON314_MAJOR_V)$(PYTHON314_PREFIX)

	# python3.14.mk Prep libpython3.14 (the library and the standard library)
	cp -a $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX)/lib/{libpython$(PYTHON314_MAJOR_V).dylib,python$(PYTHON314_MAJOR_V)} \
		$(BUILD_DIST)/libpython$(PYTHON314_MAJOR_V)$(PYTHON314_PREFIX)/lib

	# python3.14.mk pip for the iPad: patch the wheel that ensurepip installs into venvs
	# (python3.14/pip-ios-device.patch: no macOS wheel tags on an iOS device, config in
	# $(MEMO_PREFIX)/etc), with its RECORD hashes updated; pip.conf goes with the commands.
	rm -rf $(BUILD_WORK)/python3.14/xios-pip && mkdir -p $(BUILD_WORK)/python3.14/xios-pip
	cd $(BUILD_WORK)/python3.14/xios-pip && W=$$(echo $(BUILD_DIST)/libpython$(PYTHON314_MAJOR_V)$(PYTHON314_PREFIX)/lib/python$(PYTHON314_MAJOR_V)/ensurepip/_bundled/pip-*.whl) && \
		unzip -q $$W && patch -p1 < $(BUILD_FIXES)/python3.14/pip-ios-device.patch && \
		for f in pip/_vendor/packaging/tags.py pip/_internal/utils/appdirs.py; do \
			h=$$(openssl dgst -sha256 -binary $$f | base64 | tr '+/' '-_' | tr -d '='); \
			sed -i "s#^$$f,.*#$$f,sha256=$$h,$$(stat -c %s $$f)#" pip-*.dist-info/RECORD; \
			grep -q "^$$f,sha256=$$h," pip-*.dist-info/RECORD; \
		done && \
		rm -f $$W && zip -q -X -r $$W .
	rm -rf $(BUILD_WORK)/python3.14/xios-pip
	mkdir -p $(BUILD_DIST)/python$(PYTHON314_MAJOR_V)$(MEMO_PREFIX)/etc
	cp $(BUILD_FIXES)/python3.14/pip.conf $(BUILD_DIST)/python$(PYTHON314_MAJOR_V)$(MEMO_PREFIX)/etc/pip.conf

	# python3.14.mk Prep libpython3.14-dev
	cp -a $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX)/include $(BUILD_DIST)/libpython$(PYTHON314_MAJOR_V)-dev$(PYTHON314_PREFIX)
	cp -a $(BUILD_STAGE)/python3.14$(PYTHON314_PREFIX)/lib/pkgconfig $(BUILD_DIST)/libpython$(PYTHON314_MAJOR_V)-dev$(PYTHON314_PREFIX)/lib

	# python3.14.mk Prep python3
	rm -rf $(BUILD_DIST)/python3
	mkdir -p $(BUILD_DIST)/python3$(PYTHON314_PREFIX)/share/doc/python3

	# python3.14.mk Sign
	$(call SIGN,python$(PYTHON314_MAJOR_V),general.xml)
	$(call SIGN,libpython$(PYTHON314_MAJOR_V),general.xml)

	# python3.14.mk Make .debs
	$(call PACK,python$(PYTHON314_MAJOR_V),DEB_PYTHON314_V)
	$(call PACK,libpython$(PYTHON314_MAJOR_V),DEB_PYTHON314_V)
	$(call PACK,libpython$(PYTHON314_MAJOR_V)-dev,DEB_PYTHON314_V)
	$(call PACK,python3,DEB_PYTHON3_V)

	# python3.14.mk Build cleanup
	rm -rf $(BUILD_DIST)/{python,libpython}$(PYTHON314_MAJOR_V){,-dev} $(BUILD_DIST)/python3

.PHONY: python3.14 python3.14-package
