ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# 7-Zip under Procursus's package name p7zip (owner, 2026-12-16). Procursus serves p7zip 17.04,
# whose project is abandoned and has unfixed flaws in its archive parsers. This builds upstream
# 7-Zip's 7zz (every format, no 7z.so) and keeps p7zip's command and lib/p7zip names as links, so
# programs that depend on p7zip (Filza) find what they call.

SUBPROJECTS    += p7zip
P7ZIP_VERSION  := 26.06
P7ZIP_SHA256   := a4e374c8f864f51df48c2cfd0e1413ec3b2ea030deae852d6a655402ebb61ac4
P7ZIP_TARBALL  := 7z$(subst .,,$(P7ZIP_VERSION))-src.tar.xz
DEB_P7ZIP_V    ?= $(P7ZIP_VERSION)+ios1

p7zip-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/ip7z/7zip/releases/download/$(P7ZIP_VERSION)/$(P7ZIP_TARBALL))
	echo "$(P7ZIP_SHA256)  $(BUILD_SOURCE)/$(P7ZIP_TARBALL)" | sha256sum -c -
	rm -rf $(BUILD_WORK)/p7zip
	mkdir -p $(BUILD_WORK)/p7zip
	tar -xf $(BUILD_SOURCE)/$(P7ZIP_TARBALL) -C $(BUILD_WORK)/p7zip

ifneq ($(wildcard $(BUILD_WORK)/p7zip/.build_complete),)
p7zip:
	@echo "Using previously built p7zip."
else
p7zip: p7zip-setup
	# No -Werror: a newer cross clang than upstream's finds new warnings. MY_ARCH is upstream's
	# macOS target flag.
	+$(MAKE) -C $(BUILD_WORK)/p7zip/CPP/7zip/Bundles/Alone2 -f ../../cmpl_mac_arm64.mak \
		CC="$(CC) $(CFLAGS)" \
		CXX="$(CXX) $(CXXFLAGS)" \
		LDFLAGS="$(LDFLAGS)" \
		MY_ARCH= \
		CFLAGS_WARN_WALL="-Wall -Wextra"
	$(INSTALL) -Dm755 $(BUILD_WORK)/p7zip/CPP/7zip/Bundles/Alone2/b/m_arm64/7zz \
		$(BUILD_STAGE)/p7zip/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/7zz
	mkdir -p $(BUILD_STAGE)/p7zip/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib/p7zip,share/doc/p7zip}
	for n in 7z 7za 7zr; do \
		$(LN_S) 7zz $(BUILD_STAGE)/p7zip/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/$$n; \
		$(LN_S) ../../bin/7zz $(BUILD_STAGE)/p7zip/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/p7zip/$$n; \
	done
	cp $(BUILD_WORK)/p7zip/DOC/{License.txt,readme.txt,unRarLicense.txt} \
		$(BUILD_STAGE)/p7zip/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/doc/p7zip
	$(call AFTER_BUILD)
endif

p7zip-package: p7zip-stage
	rm -rf $(BUILD_DIST)/p7zip
	cp -a $(BUILD_STAGE)/p7zip $(BUILD_DIST)

	$(call SIGN,p7zip,general.xml)

	$(call PACK,p7zip,DEB_P7ZIP_V)

	rm -rf $(BUILD_DIST)/p7zip

.PHONY: p7zip p7zip-package
