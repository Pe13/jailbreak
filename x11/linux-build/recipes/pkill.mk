ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# pkill and pgrep from Apple's adv_cmds (one program, pgrep is a link to it). Procursus's
# adv-cmds builds neither, and the iPad has no procps (/proc does not exist on iOS). Apple's
# pkill reads the process table from sysmond; patch 0001 replaces that with sysctl.

SUBPROJECTS    += pkill
PKILL_VERSION  := 216.100.1
DEB_PKILL_V    ?= $(PKILL_VERSION)+ios1

pkill-setup: setup
	$(call GITHUB_ARCHIVE,apple-oss-distributions,adv_cmds,$(PKILL_VERSION),adv_cmds-$(PKILL_VERSION))
	$(call EXTRACT_TAR,adv_cmds-$(PKILL_VERSION).tar.gz,adv_cmds-adv_cmds-$(PKILL_VERSION),pkill)
	$(call DO_PATCH,pkill,pkill,-p1)

ifneq ($(wildcard $(BUILD_WORK)/pkill/.build_complete),)
pkill:
	@echo "Using previously built pkill."
else
pkill: pkill-setup
	mkdir -p $(BUILD_STAGE)/pkill/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{bin,share/man/man1}
	cd $(BUILD_WORK)/pkill/pkill && \
		$(CC) $(CFLAGS) $(LDFLAGS) -I. -D'__FBSDID(x)=' -o $(BUILD_STAGE)/pkill/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/pkill pkill.c
	$(LN_S) pkill $(BUILD_STAGE)/pkill/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/bin/pgrep
	$(INSTALL) -Dm644 $(BUILD_WORK)/pkill/pkill/pkill.1 $(BUILD_STAGE)/pkill/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/pkill.1
	$(LN_S) pkill.1 $(BUILD_STAGE)/pkill/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/man/man1/pgrep.1
	$(call AFTER_BUILD)
endif

pkill-package: pkill-stage
	# pkill.mk Package Structure
	rm -rf $(BUILD_DIST)/pkill

	# pkill.mk Prep pkill
	cp -a $(BUILD_STAGE)/pkill $(BUILD_DIST)

	# pkill.mk Sign
	$(call SIGN,pkill,general.xml)

	# pkill.mk Make .debs
	$(call PACK,pkill,DEB_PKILL_V)

	# pkill.mk Build cleanup
	rm -rf $(BUILD_DIST)/pkill

.PHONY: pkill pkill-package
