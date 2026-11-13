// Runs on the iPad, never in SpringBoard. Makes a class XCQTarget with a method
// `ping:` through the ObjC runtime's C API (so no signed ObjC metadata from this
// old-ABI build), loads a test build of XiosCmdQ.dylib hooked on that selector, and
// checks both branches: marker file present -> notification and no original call;
// marker absent -> original call and no notification.
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <notify.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <unistd.h>

static int orig_calls;
static void ping_impl(id self, SEL cmd, id sender) { orig_calls++; }

int main(int argc, char **argv) {
    const char *dylib = argc > 1 ? argv[1] : "./XiosCmdQTest.dylib";
    Class cls = objc_allocateClassPair(objc_getClass("NSObject"), "XCQTarget", 0);
    SEL sel = sel_registerName("ping:");
    class_addMethod(cls, sel, (IMP)ping_impl, "v@:@");
    objc_registerClassPair(cls);
    id obj = ((id (*)(id, SEL))objc_msgSend)((id)cls, sel_registerName("new"));

    static int notes;
    int token;
    notify_register_dispatch("com.max.xios.cmd-q", &token, dispatch_get_main_queue(),
                             ^(int t) { notes++; });
    if (!dlopen(dylib, RTLD_NOW)) { printf("FAIL dlopen: %s\n", dlerror()); return 1; }

    unlink("/var/jb/tmp/xioscmdq-test-front");
    ((void (*)(id, SEL, id))objc_msgSend)(obj, sel, 0);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.3, false);
    printf("not displayed: orig=%d notes=%d (want 1, 0)\n", orig_calls, notes);
    int ok1 = orig_calls == 1 && notes == 0;

    FILE *f = fopen("/var/jb/tmp/xioscmdq-test-front", "w"); if (f) fclose(f);
    ((void (*)(id, SEL, id))objc_msgSend)(obj, sel, 0);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.3, false);
    printf("displayed:     orig=%d notes=%d (want 1, 1)\n", orig_calls, notes);
    int ok2 = orig_calls == 1 && notes == 1;
    unlink("/var/jb/tmp/xioscmdq-test-front");
    printf(ok1 && ok2 ? "PASS\n" : "FAIL\n");
    return ok1 && ok2 ? 0 : 1;
}
