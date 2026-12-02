#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <libkern/OSCacheControl.h>
#define PG 16384
static const uint32_t RET42[] = {0x52800540, 0xd65f03c0}; /* mov w0,#42; ret */
static int run(void *p) { sys_icache_invalidate(p, 8); return ((int (*)(void))p)(); }
static void say(const char *w, int r) { printf("  %-44s %s%s\n", w, r == 0 ? "ok" : "FAIL ", r == 0 ? "" : strerror(errno)); }
static int writecode(void *p) {
    int r = mprotect(p, PG, PROT_READ | PROT_WRITE); say("mprotect RW", r); if (r) return 1;
    memcpy(p, RET42, 8);
    r = mprotect(p, PG, PROT_READ | PROT_EXEC); say("mprotect RX", r); if (r) return 1;
    printf("  execute -> %d\n", run(p)); return 0;
}
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    const char *t = argc > 1 ? argv[1] : "A1";
    size_t sz = 64u << 20;
    printf("== %s\n", t);
    if (t[0] == 'A') {
        char *b = mmap(NULL, sz, PROT_NONE, MAP_NORESERVE | MAP_PRIVATE | MAP_ANON, -1, 0);
        say("reserve PROT_NONE", b == MAP_FAILED);
        void *p = mmap(b, PG, PROT_READ | PROT_EXEC, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0);
        say("commit mmap FIXED RX", p != b); if (p != b) return 1;
        if (writecode(b)) return 1;
        if (t[1] == '1') {
            void *q = mmap(b, PG, PROT_NONE, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0);
            say("decommit mmap FIXED NONE", q != b);
            q = mmap(b, PG, PROT_READ | PROT_EXEC, MAP_FIXED | MAP_PRIVATE | MAP_ANON, -1, 0);
            say("recommit mmap FIXED RX", q != b); if (q != b) return 1;
        } else {
            say("decommit mprotect NONE", mprotect(b, PG, PROT_NONE));
            say("decommit madvise REUSABLE", madvise(b, PG, MADV_FREE_REUSABLE));
            say("recommit madvise REUSE", madvise(b, PG, MADV_FREE_REUSE));
        }
        writecode(b);
    } else if (t[0] == 'C') {
        char *b = mmap(NULL, sz, PROT_READ | PROT_EXEC, MAP_NORESERVE | MAP_PRIVATE | MAP_ANON, -1, 0);
        say("reserve RX", b == MAP_FAILED); if (b == MAP_FAILED) return 1;
        say("decommit (fresh) mprotect NONE", mprotect(b, sz, PROT_NONE));
        if (writecode(b)) return 1;
        say("decommit madvise REUSABLE (RX)", madvise(b, PG, MADV_FREE_REUSABLE));
        say("decommit madvise DONTNEED (RX)", madvise(b, PG, MADV_DONTNEED));
        say("decommit mprotect NONE", mprotect(b, PG, PROT_NONE));
        say("recommit madvise REUSE", madvise(b, PG, MADV_FREE_REUSE));
        writecode(b);
        say("madvise REUSABLE (RW)", mprotect(b, PG, PROT_READ|PROT_WRITE) || madvise(b, PG, MADV_FREE_REUSABLE));
    } else {
        char *b = mmap(NULL, sz, PROT_READ | PROT_EXEC, MAP_NORESERVE | MAP_PRIVATE | MAP_ANON, -1, 0);
        say("reserve RX", b == MAP_FAILED); if (b == MAP_FAILED) return 1;
        say("decommit mprotect NONE", mprotect(b, sz, PROT_NONE));
        say("decommit madvise REUSABLE", madvise(b, sz, MADV_FREE_REUSABLE));
        say("commit madvise REUSE", madvise(b, PG, MADV_FREE_REUSE));
        if (writecode(b)) return 1;
        say("decommit mprotect NONE", mprotect(b, PG, PROT_NONE));
        say("decommit madvise REUSABLE", madvise(b, PG, MADV_FREE_REUSABLE));
        say("recommit madvise REUSE", madvise(b, PG, MADV_FREE_REUSE));
        writecode(b);
    }
    puts("  done");
    return 0;
}
