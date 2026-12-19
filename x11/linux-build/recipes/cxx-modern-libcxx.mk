ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif
# Private libc++ 23 headers plus a C++ compiler wrapper that selects them, over the SYSTEM
# libc++.1.dylib (setup-webkit-libcxx.sh). For code that needs C++20/23 library features the
# iOS 16.x SDK's libc++ 15 headers lack. Most of those are header-only and work on iOS 16;
# std::pmr and a few others compile but aren't in the device's dylib
# (x11/docs/ios-wiki/c-and-cxx-libraries.md). Used by webkitgtk, kwin,
# xdg-desktop-portal-kde and btop. A recipe that sorts after this file may name
# $(WEBKIT_LIBCXX_DIR)/.complete as a prerequisite; one that sorts before it (btop) must name
# webkit-libcxx instead, because prerequisites are expanded when the rule is read.
WEBKIT_LIBCXX_VERSION := 23.1.4
WEBKIT_LIBCXX_SHA256  := 819ecf7351f1a66f76b2d701d8942faaf5faeb324cb90c9d5b090de142434bb2
WEBKIT_LIBCXX_DIR     := $(BUILD_TOOLS)/webkit-libcxx-$(WEBKIT_LIBCXX_VERSION)

$(WEBKIT_LIBCXX_DIR)/.complete:
	$(call DOWNLOAD_FILES,$(BUILD_SOURCE),https://github.com/llvm/llvm-project/releases/download/llvmorg-$(WEBKIT_LIBCXX_VERSION)/llvm-project-$(WEBKIT_LIBCXX_VERSION).src.tar.xz)
	bash $(BUILD_FIXES)/setup-webkit-libcxx.sh \
		$(BUILD_SOURCE)/llvm-project-$(WEBKIT_LIBCXX_VERSION).src.tar.xz \
		$(WEBKIT_LIBCXX_SHA256) $(WEBKIT_LIBCXX_DIR) $(CXX)

webkit-libcxx: $(WEBKIT_LIBCXX_DIR)/.complete

.PHONY: webkit-libcxx
