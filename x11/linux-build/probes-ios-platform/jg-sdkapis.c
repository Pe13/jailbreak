// jg-sdkapis: sdk-availability.md row "mach_vm_map, mach_vm_deallocate, mach_vm_read_overwrite: the header
// is an #error on iOS; in libSystem, Ladybird uses them". dlsym each and CALL it: allocate 1 page with
// mach_vm_map, write to it, read it back with mach_vm_read_overwrite, free with mach_vm_deallocate.
// Also dlsym's the three pthread_jit_* names, mach_vm_remap/region/protect (used by jg-remap-lib).
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk jg-sdkapis.c -o jg-sdkapis; ldid -S jg-sdkapis
// Run as mobile from /var/jb/var/mobile/tmp/jg/.
#include <dlfcn.h>
#include <mach/mach.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef uint64_t A;
int main(void)
{
    void *h = dlopen("/usr/lib/libSystem.B.dylib", RTLD_NOW);
    const char *names[] = {"mach_vm_map", "mach_vm_deallocate", "mach_vm_read_overwrite", "mach_vm_remap", "mach_vm_region",
                           "mach_vm_protect", "pthread_jit_write_protect_np", "pthread_jit_write_protect_supported_np",
                           "pthread_jit_write_with_callback_np", "accept4", "responsibility_spawnattrs_setdisclaim"};
    for (unsigned i = 0; i < sizeof names / sizeof *names; i++) printf("  %-40s %s\n", names[i], dlsym(h, names[i]) ? "present" : "ABSENT");
    kern_return_t (*vmmap)(vm_map_t, A *, A, A, int, mem_entry_name_port_t, A, boolean_t, vm_prot_t, vm_prot_t, vm_inherit_t) = dlsym(h, "mach_vm_map");
    kern_return_t (*vmdealloc)(vm_map_t, A, A) = dlsym(h, "mach_vm_deallocate");
    kern_return_t (*vmrd)(vm_map_t, A, A, A, A *) = dlsym(h, "mach_vm_read_overwrite");
    A a = 0; kern_return_t kr = vmmap(mach_task_self(), &a, 0x4000, 0, VM_FLAGS_ANYWHERE, MACH_PORT_NULL, 0, FALSE,
                                      VM_PROT_READ | VM_PROT_WRITE, VM_PROT_READ | VM_PROT_WRITE, VM_INHERIT_DEFAULT);
    printf("mach_vm_map -> kr=%d addr=%#llx\n", kr, a);
    strcpy((char *)a, "hello");
    char buf[16] = {0}; A got = 0;
    kr = vmrd(mach_task_self(), a, 6, (A)buf, &got);
    printf("mach_vm_read_overwrite -> kr=%d got=%llu \"%s\"\n", kr, got, buf);
    kr = vmdealloc(mach_task_self(), a, 0x4000);
    printf("mach_vm_deallocate -> kr=%d\n", kr);
    return 0;
}
