// jg-remap-lib: the libffi claim (jit-memory.md "Remapping signed code"): a single page of a
// signed dylib remapped with vm_remap is mapped r-- (although reported r-x), vm_protect is
// refused, while remapping the dylib's whole __TEXT stays executable.
// The dylib (built from the tiny source below, in a first compile step) has a function at the
// start of its own 16K page: "mov w0,#7; ret" followed by padding, so the page is position
// independent and callable at any address.
// Build:  CC="aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk"
//   $CC -DJG_DYLIB -dynamiclib jg-remap-lib.c -o libjgtramp.dylib && ldid -S libjgtramp.dylib
//   $CC jg-remap-lib.c -o jg-remap-lib && ldid -S jg-remap-lib
// Run as mobile in the directory holding both: ./jg-remap-lib   (loads ./libjgtramp.dylib)
#ifdef JG_DYLIB
__asm__(".text\n.balign 16384\n.globl _jg_tramp\n_jg_tramp:\n mov w0, #7\n ret\n .space 40000\n"
        ".balign 16384\n.globl _jg_tramp2\n_jg_tramp2:\n mov w0, #9\n ret\n .space 20000\n");
#else
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>
#include <libkern/OSCacheControl.h>

typedef uint64_t mach_vm_address_t;
typedef uint64_t mach_vm_size_t;
extern kern_return_t mach_vm_remap(vm_map_t, mach_vm_address_t *, mach_vm_size_t, mach_vm_address_t, int,
                                   vm_map_t, mach_vm_address_t, boolean_t, vm_prot_t *, vm_prot_t *, vm_inherit_t);
extern kern_return_t mach_vm_protect(vm_map_t, mach_vm_address_t, mach_vm_size_t, boolean_t, vm_prot_t);
extern kern_return_t mach_vm_region(vm_map_t, mach_vm_address_t *, mach_vm_size_t *, vm_region_flavor_t,
                                    vm_region_info_t, mach_msg_type_number_t *, mach_port_t *);
typedef int (*fn_t)(void);
static uintptr_t PS;

static void region(const char *tag, uintptr_t a)
{
    mach_vm_address_t ad = a; mach_vm_size_t sz = 0; vm_region_basic_info_data_64_t bi;
    mach_msg_type_number_t cnt = VM_REGION_BASIC_INFO_COUNT_64; mach_port_t on;
    kern_return_t kr = mach_vm_region(mach_task_self(), &ad, &sz, VM_REGION_BASIC_INFO_64,
                                      (vm_region_info_t)&bi, &cnt, &on);
    if (kr || ad > a) { printf("  %s: vm_region kr=%d (region starts %#llx)\n", tag, kr, ad); return; }
    printf("  %s: region %#llx size %#llx prot %c%c%c max %c%c%c\n", tag, ad, sz,
           bi.protection & 1 ? 'r' : '-', bi.protection & 2 ? 'w' : '-', bi.protection & 4 ? 'x' : '-',
           bi.max_protection & 1 ? 'r' : '-', bi.max_protection & 2 ? 'w' : '-', bi.max_protection & 4 ? 'x' : '-');
}

// Run fn in a child so a fault is a result.
static void callit(const char *tag, void *p, int expect)
{
    fflush(stdout);
    pid_t c = fork();
    if (c == 0) { sys_icache_invalidate(p, 16); _exit(((fn_t)p)() == expect ? 0 : 3); }
    int st; waitpid(c, &st, 0);
    if (WIFSIGNALED(st)) printf("  %s: call at %p -> killed by signal %d\n", tag, p, WTERMSIG(st));
    else printf("  %s: call at %p -> %s (exit %d)\n", tag, p, WEXITSTATUS(st) == 0 ? "returned the right value" : "wrong value", WEXITSTATUS(st));
}

int main(void)
{
    PS = getpagesize();
    setvbuf(stdout, NULL, _IONBF, 0);
    void *h = dlopen("./libjgtramp.dylib", RTLD_NOW);
    if (!h) { printf("dlopen: %s\n", dlerror()); return 1; }
    void *fn = dlsym(h, "jg_tramp"); Dl_info di; dladdr(fn, &di);
    uintptr_t fpage = (uintptr_t)fn & ~(PS - 1);
    printf("pagesize %#lx; jg_tramp at %p, image base %p\n", PS, fn, di.dli_fbase);
    region("original dylib page", fpage);
    callit("original", fn, 7);

    // whole __TEXT
    unsigned long tsz = 0;
    const struct mach_header_64 *mh = di.dli_fbase;
    uint8_t *tbase = getsegmentdata(mh, "__TEXT", &tsz);
    printf("__TEXT at %p size %#lx\n", tbase, tsz);

    for (int copy = 0; copy < 2; copy++) {
        printf("== single page, vm_remap copy=%d\n", copy);
        mach_vm_address_t n = 0; vm_prot_t cur = 0, max = 0;
        kern_return_t kr = mach_vm_remap(mach_task_self(), &n, PS, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                                         fpage, copy, &cur, &max, VM_INHERIT_DEFAULT);
        printf("  vm_remap kr=%d new=%#llx reported cur=%d max=%d (1=r 2=w 4=x)\n", kr, n, cur, max);
        if (kr) continue;
        region("remapped page", n);
        callit("remapped page", (void *)(n + ((uintptr_t)fn - fpage)), 7);
        kr = mach_vm_protect(mach_task_self(), n, PS, FALSE, VM_PROT_READ | VM_PROT_EXECUTE);
        printf("  vm_protect(r-x) kr=%d\n", kr);
        region("after vm_protect", n);
        kr = mach_vm_protect(mach_task_self(), n, PS, FALSE, VM_PROT_READ | VM_PROT_WRITE);
        printf("  vm_protect(rw-) kr=%d\n", kr);
        int r = mprotect((void *)n, PS, PROT_READ | PROT_EXEC);
        printf("  mprotect(r-x) = %d errno %d\n", r, r ? errno : 0);
        region("after mprotect", n);
        callit("after protect calls", (void *)(n + ((uintptr_t)fn - fpage)), 7);
    }

    printf("== whole __TEXT, vm_remap copy=0\n");
    mach_vm_address_t n = 0; vm_prot_t cur = 0, max = 0;
    kern_return_t kr = mach_vm_remap(mach_task_self(), &n, tsz, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                                     (mach_vm_address_t)tbase, FALSE, &cur, &max, VM_INHERIT_DEFAULT);
    printf("  vm_remap kr=%d new=%#llx cur=%d max=%d\n", kr, n, cur, max);
    if (!kr) {
        region("remapped __TEXT (first page)", n);
        region("remapped __TEXT (page of jg_tramp)", n + (fpage - (uintptr_t)tbase));
        callit("whole __TEXT", (void *)(n + ((uintptr_t)fn - (uintptr_t)tbase)), 7);
    }
    printf("== whole __TEXT, vm_remap copy=1\n");
    n = 0;
    kr = mach_vm_remap(mach_task_self(), &n, tsz, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                       (mach_vm_address_t)tbase, TRUE, &cur, &max, VM_INHERIT_DEFAULT);
    printf("  vm_remap kr=%d new=%#llx cur=%d max=%d\n", kr, n, cur, max);
    if (!kr) {
        region("remapped __TEXT (page of jg_tramp)", n + (fpage - (uintptr_t)tbase));
        callit("whole __TEXT copy", (void *)(n + ((uintptr_t)fn - (uintptr_t)tbase)), 7);
    }

    printf("== mmap of the signed file, r-x, at the page's file offset\n");
    int fd = open("./libjgtramp.dylib", O_RDONLY);
    off_t off = (off_t)(fpage - (uintptr_t)tbase);  // __TEXT is at file offset 0
    void *m = mmap(NULL, PS, PROT_READ | PROT_EXEC, MAP_PRIVATE, fd, off);
    printf("  mmap(r-x, MAP_PRIVATE) = %p errno %d\n", m, m == MAP_FAILED ? errno : 0);
    if (m != MAP_FAILED) {
        region("mmap'd page", (uintptr_t)m);
        callit("mmap'd page", (char *)m + ((uintptr_t)fn - fpage), 7);
    }
    return 0;
}
#endif
