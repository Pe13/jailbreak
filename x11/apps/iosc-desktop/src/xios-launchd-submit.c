/*
 * xios-launchd-submit: hand a job to launchd as a "submitted" job, the way
 * SMJobSubmit (ServiceManagement, a private framework on iOS) does.
 *
 *   xios-launchd-submit <job.plist>    submit it, replacing a job with the same Label
 *   xios-launchd-submit -r <label>     remove a submitted job (stops it)
 *
 * Why not a plist in LaunchDaemons: iOS launchd gives every job an "efficient" coalition
 * unless Apple's jetsam properties list the job's label with EnergyEfficiencyMode
 * UserInterface, and the scheduler then keeps the whole process tree on the efficiency
 * cores (2.06 GHz instead of 3.2 GHz on the M1, docs/ios-wiki/cpu-cores.md). launchd
 * honours _JetsamPropertiesIdentifier, which makes a job use another label's entry, only
 * for submitted jobs ("Ignoring _JetsamPropertiesIdentifier on a service which isn't
 * submitted"). launchd still creates the job's coalition under the job's own label, so
 * its bookkeeping stays its own.
 *
 * Submitted jobs live until reboot (a userspace reboot too), so a LaunchDaemon that runs
 * this at load resubmits them (com.max.ioscd-submit.plist). Root only.
 */
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

typedef Boolean (*submit_fn)(CFStringRef domain, CFDictionaryRef job, void *auth, CFErrorRef *error);
typedef Boolean (*remove_fn)(CFStringRef domain, CFStringRef label, void *auth, Boolean wait, CFErrorRef *error);

static submit_fn sm_submit;
static remove_fn sm_remove;
static CFStringRef sm_domain;

static void print_error(const char *what, CFErrorRef err)
{
    char buf[512] = "unknown error";
    if (err) {
        CFStringRef s = CFErrorCopyDescription(err);
        if (s) {
            CFStringGetCString(s, buf, sizeof buf, kCFStringEncodingUTF8);
            CFRelease(s);
        }
        CFRelease(err);
    }
    fprintf(stderr, "xios-launchd-submit: %s: %s\n", what, buf);
}

static int load(void)
{
    void *h = dlopen("/System/Library/PrivateFrameworks/ServiceManagement.framework/ServiceManagement", RTLD_NOW);
    if (!h) {
        fprintf(stderr, "xios-launchd-submit: ServiceManagement: %s\n", dlerror());
        return -1;
    }
    sm_submit = (submit_fn)dlsym(h, "SMJobSubmit");
    sm_remove = (remove_fn)dlsym(h, "SMJobRemove");
    CFStringRef *domain = (CFStringRef *)dlsym(h, "kSMDomainSystemLaunchd");
    if (!sm_submit || !sm_remove || !domain) {
        fprintf(stderr, "xios-launchd-submit: SMJobSubmit, SMJobRemove or kSMDomainSystemLaunchd missing\n");
        return -1;
    }
    sm_domain = *domain;
    return 0;
}

/* Removing a job that isn't there fails with an error we don't need to show. */
static void remove_quietly(CFStringRef label)
{
    CFErrorRef err = NULL;
    if (!sm_remove(sm_domain, label, NULL, true, &err) && err)
        CFRelease(err);
}

static int submit(const char *path)
{
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)path, strlen(path), false);
    CFReadStreamRef in = url ? CFReadStreamCreateWithFile(NULL, url) : NULL;
    if (url)
        CFRelease(url);
    if (!in || !CFReadStreamOpen(in)) {
        fprintf(stderr, "xios-launchd-submit: cannot read %s\n", path);
        return 1;
    }
    CFErrorRef err = NULL;
    CFPropertyListRef job = CFPropertyListCreateWithStream(NULL, in, 0, kCFPropertyListImmutable, NULL, &err);
    CFReadStreamClose(in);
    CFRelease(in);
    if (!job || CFGetTypeID(job) != CFDictionaryGetTypeID()) {
        print_error(path, err);
        return 1;
    }
    CFStringRef label = CFDictionaryGetValue(job, CFSTR("Label"));
    if (!label || CFGetTypeID(label) != CFStringGetTypeID()) {
        fprintf(stderr, "xios-launchd-submit: %s has no Label\n", path);
        return 1;
    }
    remove_quietly(label);
    if (!sm_submit(sm_domain, job, NULL, &err)) {
        print_error("SMJobSubmit", err);
        return 1;
    }
    CFRelease(job);
    return 0;
}

int main(int argc, char **argv)
{
    if (argc != 2 && !(argc == 3 && !strcmp(argv[1], "-r"))) {
        fprintf(stderr, "usage: xios-launchd-submit <job.plist> | -r <label>\n");
        return 2;
    }
    if (getuid() != 0) {
        fprintf(stderr, "xios-launchd-submit: run as root\n");
        return 1;
    }
    if (load())
        return 1;
    if (argc == 2)
        return submit(argv[1]);
    CFStringRef label = CFStringCreateWithCString(NULL, argv[2], kCFStringEncodingUTF8);
    CFErrorRef err = NULL;
    if (!sm_remove(sm_domain, label, NULL, true, &err)) {
        print_error("SMJobRemove", err);
        return 1;
    }
    return 0;
}
