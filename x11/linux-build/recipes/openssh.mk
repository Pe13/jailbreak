ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

ifeq (,$(findstring darwin,$(MEMO_TARGET)))
ifeq ($(SSH_STRAP),1)
STRAPPROJECTS   += openssh
else # ($(SSH_STRAP),1)
SUBPROJECTS     += openssh
endif # ($(SSH_STRAP),1)
else # ($(MEMO_TARGET),darwin-\*)
SUBPROJECTS     += openssh
endif
OPENSSH_VERSION := 10.6p2
# Built here against our OpenSSL. sshd refuses to start when the library's version status differs from the
# headers it was compiled with ("OpenSSL version mismatch"), so the stock Procursus sshd cannot run on our libssl3.
DEB_OPENSSH_V   ?= $(OPENSSH_VERSION)-1+ios2
# Privilege separation can no longer be turned off (removed upstream in 9.8), so Procursus's
# build_patch/openssh/ios.diff, which re-added "UsePrivilegeSeparation no", is not applied: its
# servconf.c hunks target code that is gone. The pre-auth process (sshd-auth) drops to iOS's own
# _sshd user (uid 75, in /etc/passwd) and chroots to $(MEMO_PREFIX)/var/empty. An installed
# sshd_config that still says "UsePrivilegeSeparation no" only logs a deprecation notice.
OPENSSH_CONFIGURE_ARGS += --with-privsep-user=_sshd --with-privsep-path=$(MEMO_PREFIX)/var/empty
ifeq (,$(findstring darwin,$(MEMO_TARGET)))
# configure picks the "darwin" privsep sandbox because the SDK has sandbox.h, but iOS has no
# named profiles: sshd-auth dies with "sandbox_init: pure-computation: profile not found" and
# every login fails (seen on the iPad, 10.6p2, 2026-12-14). No sandbox, as upstream now does on
# macOS SDK >= 27; sshd-auth still runs as _sshd chrooted to the empty directory.
OPENSSH_CONFIGURE_ARGS += --with-sandbox=no
# The PATH sshd gives a session. "ssh host command" reads no profile, so this is all it gets.
# The default is iOS's own directories plus $(MEMO_PREFIX)/usr/bin, without any sbin, /bin or
# usr/local of the jailbreak. The jailbreak's come first; root gets the same list.
# Rootless: $(MEMO_PREFIX)'s directories, then iOS's. Rootful: the prefix is empty and the two
# are the same. Roothide: jbroot() at run time (ports/openssh-ios patch 0001; not built or
# tested here).
OPENSSH_PATH_DIRS = $(1)/usr/local/sbin:$(1)/usr/local/bin:$(1)/usr/sbin:$(1)/usr/bin:$(1)/sbin:$(1)/bin
ifneq (,$(findstring roothide,$(MEMO_TARGET)))
OPENSSH_CONFIGURE_ARGS += --with-default-path=$(call OPENSSH_PATH_DIRS,) \
	CPPFLAGS="$(CPPFLAGS) -DXIOS_PATH_JBROOT" LIBS="-lroothide"
else ifneq (,$(MEMO_PREFIX))
OPENSSH_CONFIGURE_ARGS += --with-default-path=$(call OPENSSH_PATH_DIRS,$(MEMO_PREFIX)):/usr/sbin:/usr/bin:/sbin:/bin
else
OPENSSH_CONFIGURE_ARGS += --with-default-path=$(call OPENSSH_PATH_DIRS,)
endif
endif
# The build drops HAVE_ENDIAN_H from config.h.in (the SDK has no <endian.h>), but configure's
# declaration checks still see clang's own <endian.h> and report htobe32 and friends as declared,
# so nothing defines them and libcrux (ML-KEM, new in 10.x) fails with "undeclared function
# 'htobe32'". Say they are absent, so defines.h supplies its byte-swap fallbacks.
OPENSSH_CONFIGURE_ARGS += ac_cv_have_decl_le32toh=no ac_cv_have_decl_le64toh=no \
	ac_cv_have_decl_htole64=no ac_cv_have_decl_htobe32=no

ifeq ($(shell [ "$(CFVER_WHOLE)" -lt 1700 ] && echo 1),1)
OPENSSH_CONFIGURE_ARGS += ac_cv_func_strtonum=no
endif

ifeq (,$(findstring darwin,$(MEMO_TARGET)))
OPENSSH_EMBEDDED_SSHD_LIBS = -lcrypt
endif

openssh-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-$(OPENSSH_VERSION).tar.gz{$(comma).asc})
	$(call PGP_VERIFY,openssh-$(OPENSSH_VERSION).tar.gz,asc)
	$(call EXTRACT_TAR,openssh-$(OPENSSH_VERSION).tar.gz,openssh-$(OPENSSH_VERSION),openssh)
	# Not build_patch/openssh: that is the ios.diff described above.
	$(call DO_PATCH,openssh-ios,openssh,-p1)
ifeq (,$(findstring darwin,$(MEMO_TARGET)))
	# What ios.diff did to the shipped sshd_config, minus the privsep switch.
	grep -q '^#PermitRootLogin prohibit-password$$' $(BUILD_WORK)/openssh/sshd_config
	sed -i 's/^#PermitRootLogin prohibit-password$$/PermitRootLogin yes/' $(BUILD_WORK)/openssh/sshd_config
endif
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	sed -i 's/#UsePAM no/UsePAM yes/' $(BUILD_WORK)/openssh/sshd_config
endif #(,$(findstring ramdisk,$(MEMO_TARGET)))

ifneq ($(wildcard $(BUILD_WORK)/openssh/.build_complete),)
openssh:
	@echo "Using previously built openssh."
else
ifeq (,$(findstring darwin,$(MEMO_TARGET)))
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
openssh: openssh-setup openssl libxcrypt openpam libmd
else #(,$(findstring ramdisk,$(MEMO_TARGET)))
openssh: openssh-setup openssl libmd
endif #(,$(findstring ramdisk,$(MEMO_TARGET)))
else # (,$(findstring darwin,$(MEMO_TARGET)))
OPENSSH_CONFIGURE_ARGS += --with-keychain=apple
openssh: openssh-setup openssl libmd
endif # (,$(findstring darwin,$(MEMO_TARGET)))
	if ! [ -f $(BUILD_WORK)/openssh/configure ]; then \
		cd $(BUILD_WORK)/openssh && autoreconf; \
	fi
	sed -i '/HAVE_ENDIAN_H/d' $(BUILD_WORK)/openssh/config.h.in
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	cd $(BUILD_WORK)/openssh && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--sysconfdir=$(MEMO_PREFIX)/etc/ssh \
		--with-xauth=$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/xauth \
		--with-ssl-engine \
		--with-pam \
		check_for_libcrypt_before=1 \
		$(OPENSSH_CONFIGURE_ARGS)
	+$(MAKE) -C $(BUILD_WORK)/openssh \
		SSHDLIBS="$(OPENSSH_EMBEDDED_SSHD_LIBS) -lsandbox -lpam -ldl" \
		CONFIG_FILE="$(MEMO_PREFIX)/etc/openssh.conf" \
		piddir="$(MEMO_PREFIX)/var/run" \
		PRIVSEP_PATH="$(MEMO_PREFIX)/var/empty"
	+$(MAKE) -C $(BUILD_WORK)/openssh install \
		DESTDIR="$(BUILD_STAGE)/openssh" \
		CONFIG_FILE="$(MEMO_PREFIX)/etc/openssh.conf" \
		piddir="$(MEMO_PREFIX)/var/run" \
		PRIVSEP_PATH="$(MEMO_PREFIX)/var/empty"
	mkdir -p $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/etc/pam.d
	cp $(BUILD_MISC)/openssh/sshd $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/etc/pam.d
else # (,$(findstring ramdisk,$(MEMO_TARGET)))
	cd $(BUILD_WORK)/openssh && ./configure -C \
		$(DEFAULT_CONFIGURE_FLAGS) \
		--sysconfdir=$(MEMO_PREFIX)/etc/ssh \
		--with-ssl-engine \
		check_for_libcrypt_before=1 \
		$(OPENSSH_CONFIGURE_ARGS)
	+$(MAKE) -C $(BUILD_WORK)/openssh \
		SSHDLIBS="" \
		CONFIG_FILE="$(MEMO_PREFIX)/etc/openssh.conf" \
		piddir="$(MEMO_PREFIX)/var/run" \
		PRIVSEP_PATH="$(MEMO_PREFIX)/var/empty"
	+$(MAKE) -C $(BUILD_WORK)/openssh install \
		DESTDIR="$(BUILD_STAGE)/openssh" \
		CONFIG_FILE="$(MEMO_PREFIX)/etc/openssh.conf" \
		piddir="$(MEMO_PREFIX)/var/run" \
		PRIVSEP_PATH="$(MEMO_PREFIX)/var/empty"
endif #(,$(findstring ramdisk,$(MEMO_TARGET)))
	mkdir -p $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/Library/LaunchDaemons
	cp $(BUILD_MISC)/openssh/com.openssh.sshd.plist $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/Library/LaunchDaemons
	cp $(BUILD_MISC)/openssh/sshd-keygen-wrapper $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec
	sed -i -e 's|@MEMO_PREFIX@|$(MEMO_PREFIX)|g' -e 's|@MEMO_SUB_PREFIX@|$(MEMO_SUB_PREFIX)|g' $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/sshd-keygen-wrapper $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/Library/LaunchDaemons/com.openssh.sshd.plist
	# DSA is gone since 10.0: ssh-keygen -t dsa fails, and the wrapper would retry it on every connection.
	sed -i '/ssh_host_dsa_key/d' $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/sshd-keygen-wrapper
	cp $(BUILD_WORK)/openssh/contrib/ssh-copy-id $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin
	cp $(BUILD_WORK)/openssh/contrib/ssh-copy-id.1 $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/
	chmod 0755 $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/ssh-copy-id
	$(call AFTER_BUILD)
endif

openssh-package: openssh-stage
	# openssh.mk Package Structure
	rm -rf $(BUILD_DIST)/openssh{,-sftp-server,-server,-client}
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	mkdir -p $(BUILD_DIST)/openssh \
		$(BUILD_DIST)/openssh-client/{$(MEMO_PREFIX)/var/empty,$(MEMO_PREFIX)/etc/ssh,$(MEMO_PREFIX)/$(MEMO_SUB_PREFIX)/{libexec,share/man/{man1,man5,man8}}} \
		$(BUILD_DIST)/openssh-server/{$(MEMO_PREFIX)/etc/ssh,$(MEMO_PREFIX)/$(MEMO_SUB_PREFIX)/{libexec,share/man/{man5,man8}}} \
		$(BUILD_DIST)/openssh-sftp-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{libexec,/share/man/man8}
else
	mkdir -p $(BUILD_DIST)/openssh \
		$(BUILD_DIST)/openssh-client/{$(MEMO_PREFIX)/var/empty,$(MEMO_PREFIX)/etc/ssh,$(MEMO_PREFIX)/$(MEMO_SUB_PREFIX)/libexec} \
		$(BUILD_DIST)/openssh-server/{$(MEMO_PREFIX)/etc/ssh,$(MEMO_PREFIX)/$(MEMO_SUB_PREFIX)/libexec} \
		$(BUILD_DIST)/openssh-sftp-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec
endif

	# openssh.mk Prep openssh-client
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/etc/ssh/ssh_config $(BUILD_DIST)/openssh-client/$(MEMO_PREFIX)/etc/ssh
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin $(BUILD_DIST)/openssh-client/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/{ssh-keysign,ssh-pkcs11-helper,ssh-sk-helper} $(BUILD_DIST)/openssh-client/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1 $(BUILD_DIST)/openssh-client/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man5/ssh_config.5$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/openssh-client/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man5
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man8/{ssh-keysign.8,ssh-pkcs11-helper.8,ssh-sk-helper.8}$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/openssh-client/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man8
endif

	# openssh.mk Prep openssh-server
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/etc/ssh/{moduli,sshd_config} $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)/etc/ssh
ifeq (,$(findstring darwin,$(MEMO_TARGET)))
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/etc/pam.d $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)/etc
endif
endif
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/sbin $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/{sshd-keygen-wrapper,sshd-session,sshd-auth} $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man5/{moduli.5,sshd_config.5}$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man5
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man8/sshd.8$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man8
endif
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)/Library $(BUILD_DIST)/openssh-server/$(MEMO_PREFIX)

	# openssh.mk Prep openssh-sftp-server
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/sftp-server $(BUILD_DIST)/openssh-sftp-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/libexec/
ifeq (,$(findstring ramdisk,$(MEMO_TARGET)))
	cp -a $(BUILD_STAGE)/openssh/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man8/sftp-server.8$(MEMO_MANPAGE_SUFFIX) $(BUILD_DIST)/openssh-sftp-server/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man8
endif
	# openssh.mk Sign
	$(call SIGN,openssh-client,general.xml)
	$(call SIGN,openssh-server,pam.xml)
	$(call SIGN,openssh-sftp-server,general.xml)

	# openssh.mk Make .debs
	$(call PACK,openssh,DEB_OPENSSH_V)
	$(call PACK,openssh-client,DEB_OPENSSH_V)
	$(call PACK,openssh-server,DEB_OPENSSH_V)
	$(call PACK,openssh-sftp-server,DEB_OPENSSH_V)

	# openssh.mk Build cleanup
	rm -rf $(BUILD_DIST)/openssh{,-sftp-server,-server,-client}

.PHONY: openssh openssh-package
