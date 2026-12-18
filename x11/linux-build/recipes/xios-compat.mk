ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# Header-only compatibility shims for functions iOS's libSystem lacks at run time (pipe2,
# reallocarray, C11 threads and uchar, POSIX timers, wordexp, unnamed semaphores, socket
# flags and accept4, memfd_create), and the jailbreak's shell for popen. Local
# source: the headers are x11/packages/xios-compat/include/xios-compat/*.h, and their tests
# (built for iOS, run on the iPad) are x11/packages/xios-compat/tests/. No tarball, nothing
# compiled. Installs to <prefix>/include/xios-compat/ and is staged into build_base, so a
# recipe that needs a shim lists xios-compat as a prerequisite and force-includes a header:
#   c_args = ['-include', '$(XIOS_COMPAT_INC)/xios-pipe2.h']
# and adds -I$(XIOS_COMPAT_INC)/std when its sources include <threads.h> or <uchar.h>
# unpatched (FIX_STRATEGIES 8.79). Packaged as xios-compat-dev for on-device developers.

SUBPROJECTS         += xios-compat
XIOS_COMPAT_VERSION := 1.2.0
DEB_XIOS_COMPAT_V   ?= $(XIOS_COMPAT_VERSION)-1
XIOS_COMPAT_SRC     := $(XIOS_X11_DIR)/packages/xios-compat/include/xios-compat
XIOS_COMPAT_INC     := $(BUILD_BASE)$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat

# For programs that exec "/bin/sh" (xios-shell.h) or call popen() (xios-popen.h). Rootful: the
# prefix is empty and the shell stays /bin/sh. Roothide isn't built or tested here.
ifneq (,$(findstring roothide,$(MEMO_TARGET)))
XIOS_SHELL_CFLAGS   := -DXIOS_SHELL_PATH_JBROOT
XIOS_SHELL_LIBS     := -lroothide
else
XIOS_SHELL_CFLAGS   := -DXIOS_SHELL_PREFIX=$(MEMO_PREFIX)
XIOS_SHELL_LIBS     :=
endif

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
	rm -rf $(BUILD_STAGE)/xios-compat
	mkdir -p $(BUILD_WORK)/xios-compat $(BUILD_STAGE)/xios-compat/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat/std
	install -m 0644 $(XIOS_COMPAT_SRC)/*.h $(BUILD_STAGE)/xios-compat/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat/
	install -m 0644 $(XIOS_COMPAT_SRC)/std/*.h $(BUILD_STAGE)/xios-compat/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/xios-compat/std/
	$(call AFTER_BUILD,copy)
endif

xios-compat-package: xios-compat-stage
	rm -rf $(BUILD_DIST)/xios-compat-dev
	mkdir -p $(BUILD_DIST)/xios-compat-dev
	cp -a $(BUILD_STAGE)/xios-compat/. $(BUILD_DIST)/xios-compat-dev/
	$(call PACK,xios-compat-dev,DEB_XIOS_COMPAT_V)
	rm -rf $(BUILD_DIST)/xios-compat-dev

.PHONY: xios-compat xios-compat-package
