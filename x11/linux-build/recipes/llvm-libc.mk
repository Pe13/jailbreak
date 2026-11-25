ifneq ($(PROCURSUS),1)
$(error Use the main Makefile)
endif

# The header-only math functions of LLVM libc, for Ladybird, at the commit its vcpkg port pins. Nothing to compile and no
# deb. Only libc/ is checked out of llvm-project.
SUBPROJECTS      += llvm-libc
LLVM_LIBC_COMMIT := e54169423e7ee5d8b41c2f1b6f7a59000c901ee0

llvm-libc-setup: setup
	if [ ! -d $(BUILD_WORK)/llvm-libc/libc ]; then \
		mkdir -p $(BUILD_WORK)/llvm-libc && \
		git -C $(BUILD_WORK)/llvm-libc init -q && \
		git -C $(BUILD_WORK)/llvm-libc sparse-checkout set --no-cone /libc/hdr /libc/include /libc/shared /libc/src/__support /libc/src/string/memory_utils && \
		git -C $(BUILD_WORK)/llvm-libc remote add origin https://github.com/llvm/llvm-project && \
		git -C $(BUILD_WORK)/llvm-libc fetch -q --depth 1 --filter=blob:none origin $(LLVM_LIBC_COMMIT) && \
		git -C $(BUILD_WORK)/llvm-libc -c advice.detachedHead=false checkout -q FETCH_HEAD; \
	fi

ifneq ($(wildcard $(BUILD_WORK)/llvm-libc/.build_complete),)
llvm-libc:
	@echo "Using previously built llvm-libc."
else
llvm-libc: llvm-libc-setup
	rm -rf $(BUILD_STAGE)/llvm-libc
	mkdir -p $(BUILD_STAGE)/llvm-libc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/llvm-libc
	cd $(BUILD_WORK)/llvm-libc/libc && find hdr include shared src/__support src/string/memory_utils -name '*.h' | \
		cpio -pdm --quiet $(BUILD_STAGE)/llvm-libc/$(MEMO_PREFIX)$(MEMO_SUB_PREFIX)/include/llvm-libc
	$(call AFTER_BUILD,copy)
endif

.PHONY: llvm-libc
