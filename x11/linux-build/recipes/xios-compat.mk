ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Compatibility functions iOS's libSystem lacks at run time (pipe2, reallocarray, C11 threads and
# uchar, POSIX timers, wordexp, unnamed semaphores, socket flags and accept4, memfd_create, popen
# through the jailbreak's shell), in libxios-compat.1.dylib, with headers that declare them and map
# the standard names. Local source: x11/packages/xios-compat (include/xios-compat/*.h, src/*.c, one
# per header, compiled with XIOS_COMPAT_BUILDING; tests/, built for iOS and run on the iPad).
# A header links the library by itself (xios-compat-lib.h: LC_LINKER_OPTION; ld64 keeps it only
# where a function is used), so a recipe that needs a shim lists xios-compat as a prerequisite and
# includes or force-includes a header, with no -l flag:
#   c_args = ['-include', '$(XIOS_COMPAT_INC)/xios-pipe2.h']
# and adds -I$(XIOS_COMPAT_INC)/std when its sources include <threads.h> or <uchar.h> unpatched
# (FIX_STRATEGIES 8.79). popen needs nothing: setup builds the library into build_base and
# build_base's <stdio.h> includes xios-popen.h (procursus-common-edits.py, xios_compat_link). PACK adds
# Depends: libxios-compat1 to any package that links it (same file). src/exports.txt lists what
# the library exports; the build fails if one goes missing, since installed programs use them.
# Packages: libxios-compat1 (the library), xios-compat-dev (headers, for on-device developers;
# clang-21's SDK header wrappers use xios-popen.h from it).

SUBPROJECTS         += xios-compat
XIOS_COMPAT_VERSION := 2.1.0
DEB_XIOS_COMPAT_V   ?= $(XIOS_COMPAT_VERSION)-1
XIOS_COMPAT_SRC     := $(XIOS_X11_DIR)/packages/xios-compat/include/xios-compat
XIOS_COMPAT_INC     := $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat
XIOS_COMPAT_DIR     := $(XIOS_X11_DIR)/packages/xios-compat

# For programs that exec "/bin/sh" (xios-shell.h) or call popen() (xios-popen.h). Rootful: the
# prefix is empty and the shell stays /bin/sh. Roothide isn't built or tested here.
ifneq (,$(findstring roothide,$(MEMO_TARGET)))
XIOS_SHELL_CFLAGS   := -DXIOS_SHELL_PATH_JBROOT
XIOS_SHELL_LIBS     := -lroothide
else
XIOS_SHELL_CFLAGS   := -DXIOS_SHELL_PREFIX=$(MEMO_PREFIX)
XIOS_SHELL_LIBS     :=
endif

# Builds libxios-compat.1.dylib (and the libxios-compat.dylib link) into $(1)/lib and puts its
# objects in $(2). Used by the recipe and by setup (procursus-common-edits.py, xios_compat_link), so
# every package can link it without listing xios-compat. The library's own shell is fixed here
# (XIOS_SHELL_CFLAGS).
XIOS_COMPAT_BUILD_LIB = \
	mkdir -p $(1)/lib $(2) && \
	for f in $(XIOS_COMPAT_DIR)/src/*.c; do \
		$(CC) $(CFLAGS) -std=gnu11 -fvisibility=hidden $(XIOS_SHELL_CFLAGS) -I$(XIOS_COMPAT_DIR)/include \
			-c $$f -o $(2)/$$(basename $$f .c).o || exit 1; \
	done && \
	$(CC) $(LDFLAGS) -dynamiclib -install_name @rpath/libxios-compat.1.dylib -compatibility_version 1 \
		-current_version $(XIOS_COMPAT_VERSION) $(2)/*.o $(XIOS_SHELL_LIBS) -o $(1)/lib/libxios-compat.1.dylib && \
	$(LN_S) libxios-compat.1.dylib $(1)/lib/libxios-compat.dylib && \
	$(NM) -gU $(1)/lib/libxios-compat.1.dylib | awk '{print $$3}' | sort | \
		diff -u $(XIOS_COMPAT_DIR)/src/exports.txt - >&2 || { echo "libxios-compat: exports differ from src/exports.txt" >&2; exit 1; }

# gettext's own libintl for plain tools. build_base's libintl.h and libintl.dylib are libgtkintl's,
# the GLib bridge (FIX_STRATEGIES 8.1): the header renames gettext() to g_libintl_gettext(), so a
# tool built with them needs an undeclared libgtkintl, and pointing the binary at libintl.8
# afterwards (install_name_tool) makes it abort at launch. Put these first in CPPFLAGS and LDFLAGS,
# with gettext as a prerequisite. The header also lets old configure scripts find the translations.
XIOS_INTL_CPPFLAGS  := -I$(BUILD_STAGE)/gettext$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include
XIOS_INTL_LDFLAGS   := -L$(BUILD_STAGE)/gettext$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib

ifneq ($(wildcard $(BUILD_WORK)/xios-compat/.build_complete),)
xios-compat:
	@echo "Using previously built xios-compat."
else
xios-compat:
	rm -rf $(BUILD_STAGE)/xios-compat $(BUILD_WORK)/xios-compat
	mkdir -p $(BUILD_WORK)/xios-compat $(BUILD_STAGE)/xios-compat/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat/std
	install -m 0644 $(XIOS_COMPAT_SRC)/*.h $(BUILD_STAGE)/xios-compat/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat/
	install -m 0644 $(XIOS_COMPAT_SRC)/std/*.h $(BUILD_STAGE)/xios-compat/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat/std/
	$(call XIOS_COMPAT_BUILD_LIB,$(BUILD_STAGE)/xios-compat$(MEMO_PREFIX)$(MEMO_SUB_PREFIX),$(BUILD_WORK)/xios-compat/obj)
	$(call AFTER_BUILD,copy)
endif

xios-compat-package: xios-compat-stage
	rm -rf $(BUILD_DIST)/libxios-compat1 $(BUILD_DIST)/xios-compat-dev
	mkdir -p $(BUILD_DIST)/libxios-compat1$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib \
		$(BUILD_DIST)/xios-compat-dev$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib
	cp -a $(BUILD_STAGE)/xios-compat$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libxios-compat.1.dylib \
		$(BUILD_DIST)/libxios-compat1$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	cp -a $(BUILD_STAGE)/xios-compat$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include \
		$(BUILD_DIST)/xios-compat-dev$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/
	cp -a $(BUILD_STAGE)/xios-compat$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/libxios-compat.dylib \
		$(BUILD_DIST)/xios-compat-dev$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/
	$(call SIGN,libxios-compat1,general.xml)
	$(call PACK,libxios-compat1,DEB_XIOS_COMPAT_V)
	$(call PACK,xios-compat-dev,DEB_XIOS_COMPAT_V)
	rm -rf $(BUILD_DIST)/libxios-compat1 $(BUILD_DIST)/xios-compat-dev

.PHONY: xios-compat xios-compat-package
