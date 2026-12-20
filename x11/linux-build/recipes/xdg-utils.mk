ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# xdg-utils (freedesktop.org): xdg-open, xdg-mime, xdg-settings and friends. Shell scripts that
# pass the work to the desktop's own tools; here that is GLib's gio (see the patches).
#
# Upstream makes the man pages and the --help text with xmlto and a text browser, which the host
# does not have. The same DocBook sources go through xsltproc and groff instead. The sha256 is of
# GitLab's tag archive, as fetched 2026-12-20 (1.2.1 has no release tarball).

SUBPROJECTS       += xdg-utils
XDG-UTILS_VERSION := 1.2.1
XDG-UTILS_SHA256  := f6b648c064464c2636884c05746e80428110a576f8daacf46ef2e554dcfdae75
DEB_XDG-UTILS_V   ?= $(XDG-UTILS_VERSION)+ios1

XDG-UTILS_SCRIPTS := xdg-desktop-menu xdg-desktop-icon xdg-mime xdg-icon-resource xdg-open xdg-email xdg-screensaver xdg-settings
XDG-UTILS_MANXSL  := http://docbook.sourceforge.net/release/xsl/current/manpages/docbook.xsl

xdg-utils-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://gitlab.freedesktop.org/xdg/xdg-utils/-/archive/v$(XDG-UTILS_VERSION)/xdg-utils-v$(XDG-UTILS_VERSION).tar.gz)
	$(call CHECKSUM_VERIFY,sha256,xdg-utils-v$(XDG-UTILS_VERSION).tar.gz,$(XDG-UTILS_SHA256))
	$(call EXTRACT_TAR,xdg-utils-v$(XDG-UTILS_VERSION).tar.gz,xdg-utils-v$(XDG-UTILS_VERSION),xdg-utils)
	$(call DO_PATCH,xdg-utils,xdg-utils,-p1)

ifneq ($(wildcard $(BUILD_WORK)/xdg-utils/.build_complete),)
xdg-utils:
	@echo "Using previously built xdg-utils."
else
xdg-utils: xdg-utils-setup
	mkdir -p $(BUILD_STAGE)/xdg-utils$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,share/man/man1}
	set -e -o pipefail; cd $(BUILD_WORK)/xdg-utils/scripts; \
	for s in $(XDG-UTILS_SCRIPTS); do \
		xsltproc --nonet -o man/$$s.1 $(XDG-UTILS_MANXSL) desc/$$s.xml; \
		groff -man -Tascii -P-cbou man/$$s.1 | sed -e '1d;$$d' \
			-e 's/^NAME$$/Name\n/;s/^SYNOPSIS$$/Synopsis\n/;s/^DESCRIPTION$$/Description\n/' > $$s.txt; \
		grep -q '^Description$$' $$s.txt; \
		awk -f generate-help-script.awk $$s.in | \
			sed -e "s/@NAME@/$$s/g" -e 's|@MEMO_PREFIX@|$(MEMO_PREFIX)|g' > $$s; \
		sh -n $$s; \
		install -m755 $$s $(BUILD_STAGE)/xdg-utils$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/$$s; \
		install -m644 man/$$s.1 $(BUILD_STAGE)/xdg-utils$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/$$s.1; \
	done
	$(call AFTER_BUILD)
endif

xdg-utils-package: xdg-utils-stage
	rm -rf $(BUILD_DIST)/xdg-utils
	mkdir -p $(BUILD_DIST)/xdg-utils
	cp -a $(BUILD_STAGE)/xdg-utils/. $(BUILD_DIST)/xdg-utils/
	$(call PACK,xdg-utils,DEB_XDG-UTILS_V)
	rm -rf $(BUILD_DIST)/xdg-utils

.PHONY: xdg-utils xdg-utils-package
