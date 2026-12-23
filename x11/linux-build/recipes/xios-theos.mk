ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# For recipes whose source is a Theos project (com.max.xioscmdq, com.max.xiosprefs, com.pe13.keyremap):
#   $(call XIOS_THEOS_STAGE,<project dir>,<work dir>)
# checks Theos's toolchain, then runs the project's own `make stage` into <work dir>/stage. Theos signs
# what it builds, and lays the stage out without the rootless prefix (it adds /var/jb only in its own
# packaging step), so the recipe copies the stage under MEMO_PREFIX.
#
# The toolchain has to be the version pinned in x11/tools/install-swift-toolchain.sh, or newer
# (bin/setup-linux-host.sh theos installs it and links it into Theos). The Swift 5.8 one Theos used to
# come with has clang 13, which makes the old arm64e ABI: SpringBoard crashes or refuses to load that
# (AGENT_GUIDE.md section 14).

XIOS_THEOS       ?= $(or $(THEOS),$(HOME)/theos)
XIOS_THEOS_SWIFT  = $(shell sed -n 's/^SWIFT_V=//p' $(XIOS_X11_DIR)/tools/install-swift-toolchain.sh)

XIOS_THEOS_CHECK = \
	want=$(XIOS_THEOS_SWIFT); \
	have=$$("$(XIOS_THEOS)/toolchain/linux/iphone/bin/swiftc" --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*[0-9]\).*/\1/p' | head -n1); \
	[ -n "$$want" ] || { echo "ERROR: no SWIFT_V in install-swift-toolchain.sh" >&2; exit 1; }; \
	[ "$$(printf '%s\n' "$$want" "$${have:-0}" | sort -V | head -n1)" = "$$want" ] || { \
		echo "ERROR: $@ is built with Theos, which needs the Swift $$want toolchain or newer; the one in $(XIOS_THEOS) is $${have:-missing}." >&2; \
		echo "Install it with bin/setup-linux-host.sh theos (in the jailbreak repo)." >&2; exit 1; }

# A clean environment: Procursus's CC, CFLAGS and the rest must not reach Theos.
XIOS_THEOS_STAGE = \
	$(XIOS_THEOS_CHECK); \
	rm -rf $(2) && mkdir -p $(2) && cd $(1) && \
	env -i HOME="$(HOME)" PATH="/usr/bin:/bin" THEOS="$(XIOS_THEOS)" \
		make clean stage FINALPACKAGE=1 THEOS_STAGING_DIR=$(2)/stage
