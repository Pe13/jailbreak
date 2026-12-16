ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# ca-certificates, built here because Procursus's is old (owner, 2026-12-16). Replaces Procursus's
# cacerts.mk, which converts whatever Mozilla serves on the day of the build; this takes one dated
# bundle of the same Mozilla roots from curl.se, pinned by checksum. Data only, nothing to sign.
#
# The bundle is shipped under usr/share and copied to etc/ssl/certs by the postinst: PACK makes
# every file under etc a conffile, and dpkg would then silently keep an edited old bundle instead
# of installing the new one.

STRAPPROJECTS  += cacerts
CACERTS_VERSION := 2026-12-03
CACERTS_SHA256  := e356a5219f234da64b8589947e3a6f1ed9fc0906358c8d354d804bf3c0ff2f12
DEB_CACERTS_V   ?= $(subst -,,$(CACERTS_VERSION))+ios1

cacerts-setup: setup
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://curl.se/ca/cacert-$(CACERTS_VERSION).pem)
	echo "$(CACERTS_SHA256)  $(BUILD_SOURCE)/cacert-$(CACERTS_VERSION).pem" | sha256sum -c -

ifneq ($(wildcard $(BUILD_WORK)/cacerts/.build_complete),)
cacerts:
	@echo "Using previously built cacerts."
else
cacerts: cacerts-setup
	mkdir -p $(BUILD_WORK)/cacerts
	printf '## git ##\ngit config --global http.sslCAInfo %s >/dev/null 2>&1\n' \
		"$(MEMO_PREFIX)/etc/ssl/certs/cacert.pem" > $(BUILD_WORK)/cacerts/cacerts.bootstrap.sh
	rm -rf $(BUILD_STAGE)/cacerts
	mkdir -p $(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)/etc/{profile.d,ssl/certs} \
		$(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/ca-certificates
	cp $(BUILD_WORK)/cacerts/cacerts.bootstrap.sh $(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)/etc/profile.d
	cp $(BUILD_SOURCE)/cacert-$(CACERTS_VERSION).pem \
		$(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/ca-certificates/cacert.pem
	$(LN_S) certs/cacert.pem $(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)/etc/ssl/cert.pem
	$(call AFTER_BUILD)
endif

cacerts-package: cacerts-stage
	rm -rf $(BUILD_DIST)/ca-certificates
	mkdir -p $(BUILD_DIST)/ca-certificates/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/{lib/ssl,share}
	cp -a $(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)/etc $(BUILD_DIST)/ca-certificates/$(MEMO_PREFIX)
	cp -a $(BUILD_STAGE)/cacerts/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share/ca-certificates \
		$(BUILD_DIST)/ca-certificates/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/share
	$(LN_S) $(MEMO_PREFIX)/etc/ssl/certs $(BUILD_DIST)/ca-certificates/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/ssl
	$(LN_S) $(MEMO_PREFIX)/etc/ssl/certs/cacert.pem $(BUILD_DIST)/ca-certificates/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/lib/ssl
	$(FAKEROOT) chmod a+x $(BUILD_DIST)/ca-certificates/$(MEMO_PREFIX)/etc/profile.d/cacerts.bootstrap.sh

	$(call PACK,ca-certificates,DEB_CACERTS_V)

	rm -rf $(BUILD_DIST)/ca-certificates

.PHONY: cacerts cacerts-package
