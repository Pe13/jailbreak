/* launchd-submit-jpi.c: does launchd honour _JetsamPropertiesIdentifier on a submitted job?
 * Submits a job through SMJobSubmit (ServiceManagement, private on iOS) that runs cpu-cluster
 * (next to it, in /var/jb/var/mobile/tmp/cpuc) as mobile, with or without the key, and leaves
 * it there; launchd-submit-jpi.sh runs it both ways and removes the jobs. Root only.
 *   launchd-submit-jpi submit <label> <jetsam-id or -> | launchd-submit-jpi remove <label>
 * Build on the iPad: clang -O1 launchd-submit-jpi.c -o launchd-submit-jpi -framework CoreFoundation */
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
typedef Boolean (*submit_t)(CFStringRef, CFDictionaryRef, void *, CFErrorRef *);
typedef Boolean (*remove_t)(CFStringRef, CFStringRef, void *, Boolean, CFErrorRef *);
static CFStringRef S(const char *s) { return CFStringCreateWithCString(NULL, s, kCFStringEncodingUTF8); }
int main(int c, char **v) {
	void *h = dlopen("/System/Library/PrivateFrameworks/ServiceManagement.framework/ServiceManagement", RTLD_NOW);
	submit_t sub = h ? (submit_t)dlsym(h, "SMJobSubmit") : NULL; remove_t rem = h ? (remove_t)dlsym(h, "SMJobRemove") : NULL;
	CFStringRef *dom = h ? (CFStringRef *)dlsym(h, "kSMDomainSystemLaunchd") : NULL;
	printf("SMJobSubmit %p SMJobRemove %p domain %p\n", sub, rem, dom);
	if (!sub || !dom || c < 3) return 1;
	CFErrorRef err = NULL;
	if (!strcmp(v[1], "remove")) { Boolean ok = rem(*dom, S(v[2]), NULL, true, &err); printf("remove %d\n", ok); if (err) CFShow(err); return !ok; }
	char cmd[512]; snprintf(cmd, sizeof cmd, "/var/jb/var/mobile/tmp/cpuc/cpu-cluster %s 1 > /var/jb/var/mobile/tmp/cpuc/out-%s.txt", v[2], v[2]);
	const void *args[] = { S("/var/jb/bin/bash"), S("-c"), S(cmd) };
	CFArrayRef a = CFArrayCreate(NULL, args, 3, &kCFTypeArrayCallBacks);
	CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	CFDictionarySetValue(d, S("Label"), S(v[2]));
	CFDictionarySetValue(d, S("ProgramArguments"), a);
	CFDictionarySetValue(d, S("UserName"), S("mobile"));
	CFDictionarySetValue(d, S("ProcessType"), S("Interactive"));
	CFDictionarySetValue(d, S("RunAtLoad"), kCFBooleanTrue);
	if (c > 3 && strcmp(v[3], "-")) CFDictionarySetValue(d, S("_JetsamPropertiesIdentifier"), S(v[3]));
	Boolean ok = sub(*dom, d, NULL, &err);
	printf("submit %d\n", ok); if (err) CFShow(err);
	return !ok;
}
