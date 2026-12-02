// jg-addrspace: how much address space can a process reserve? (jit-memory.md "Address space":
// "under 8 GiB, 32 GiB with com.apple.developer.kernel.extended-virtual-addressing").
// Measures (1) the largest single mmap(PROT_NONE, MAP_NORESERVE) by bisection and (2) the total
// reservable with 1 GiB chunks, then (3) whether a 1 GiB chunk can be made read/write and touched.
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk jg-addrspace.c -o jg-addrspace
// Sign:  ldid -S jg-addrspace        (plain)   |   ldid -Sjg-addrspace-eva.xml jg-addrspace   (entitlement
//        com.apple.developer.kernel.extended-virtual-addressing = true; file saved next to this probe)
// Run as mobile from /var/jb/var/mobile/tmp/jg/.
#include <stdio.h>
#include <stdint.h>
#include <sys/mman.h>
#include <errno.h>
#include <string.h>
#include <stdlib.h>
int main(void)
{
    const uint64_t G = 1ull << 30;
    setvbuf(stdout, NULL, _IONBF, 0);
    uint64_t lo = 0, hi = 1ull << 40;  // GiB granularity
    lo = 0; hi = 1024;
    while (lo < hi) {
        uint64_t mid = (lo + hi + 1) / 2;
        void *p = mmap(NULL, mid * G, PROT_NONE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE, -1, 0);
        if (p != MAP_FAILED) { munmap(p, mid * G); lo = mid; } else hi = mid - 1;
    }
    printf("largest single PROT_NONE|MAP_NORESERVE reservation: %llu GiB\n", (unsigned long long)lo);
    uint64_t n = 0;
    for (;; n++) {
        void *p = mmap(NULL, G, PROT_NONE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE, -1, 0);
        if (p == MAP_FAILED) { printf("1 GiB chunks reserved before failure: %llu (errno %d %s)\n", (unsigned long long)n, errno, strerror(errno)); break; }
        if (n > 4000) { printf("stopped at 4000 chunks\n"); break; }
    }
    void *q = mmap(NULL, 1 * G, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE, -1, 0);
    printf("1 GiB read/write NORESERVE after exhaustion: %s\n", q == MAP_FAILED ? strerror(errno) : "ok");
    return 0;
}
