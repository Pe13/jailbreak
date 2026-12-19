/* audio-rt.c: what the audio ports (pulseaudio, portaudio, portmidi) assume about iOS.
 *
 *   timebase    mach_timebase_info (the Mach time unit thread policies use)
 *   cpufreq     sysctlbyname("hw.cpufrequency"), which upstream PulseAudio needs for real time
 *   rt-policy   THREAD_TIME_CONSTRAINT_POLICY set and read back (pulseaudio patch 0002's values)
 *   rt-jitter   lateness of 5 ms mach_wait_until wakeups, default thread vs time-constraint
 *   procargs    sysctl KERN_PROCARGS / KERN_PROCARGS2 on the own pid (pulseaudio patch 0001)
 *   execpath    _NSGetExecutablePath (patch 0001's replacement)
 *   session     AVAudioSession route channels before and after a mixable activation
 *               (portaudio patch 0003 reads them before activating)
 *   coremidi    MIDIClientCreate and the endpoint counts from a plain process (portmidi)
 *
 * Build (host):
 *   /home/pi/cctools/bin/aarch64-apple-darwin-clang -arch arm64 \
 *     -isysroot /home/pi/cctools/SDK/iPhoneOS.sdk -miphoneos-version-min=16.0 -O2 -Wall \
 *     audio-rt.c -o audio-rt -framework CoreFoundation -framework CoreMIDI \
 *     -framework AVFoundation -lobjc
 *   ldid -S<Procursus>/build_misc/entitlements/general.xml audio-rt   (what pulseaudio is signed with)
 * Run as mobile from /var/jb/var/mobile/tmp; one line per case.
 */
#include <errno.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <mach/thread_policy.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>
#include <CoreMIDI/CoreMIDI.h>

static mach_timebase_info_data_t tb;

static uint64_t ns_to_abs(uint64_t ns) { return ns * tb.denom / tb.numer; }
static double abs_to_us(uint64_t a) { return (double)a * tb.numer / tb.denom / 1000.0; }

static int set_rt(void)
{
    struct thread_time_constraint_policy p;
    uint64_t ms = ns_to_abs(1000000);
    p.period = (uint32_t)(5 * ms);
    p.computation = (uint32_t)ms;
    p.constraint = (uint32_t)(5 * ms);
    p.preemptible = 1;
    return thread_policy_set(pthread_mach_thread_np(pthread_self()), THREAD_TIME_CONSTRAINT_POLICY,
                             (thread_policy_t)&p, THREAD_TIME_CONSTRAINT_POLICY_COUNT);
}

struct jit { int rt; int kr; double max_us, mean_us; int over1ms; };

static void *jitter_thread(void *arg)
{
    struct jit *j = arg;
    const int n = 400;
    double sum = 0;
    j->kr = j->rt ? set_rt() : 0;
    uint64_t period = ns_to_abs(5000000), next = mach_absolute_time() + period;
    for (int i = 0; i < n; i++, next += period) {
        mach_wait_until(next);
        double late = abs_to_us(mach_absolute_time() - next);
        sum += late;
        if (late > j->max_us) j->max_us = late;
        if (late > 1000) j->over1ms++;
    }
    j->mean_us = sum / n;
    return NULL;
}

static void jitter(int rt)
{
    pthread_t t;
    struct jit j = { .rt = rt };
    pthread_create(&t, NULL, jitter_thread, &j);
    pthread_join(t, NULL);
    printf("rt-jitter %s: kr=%d 400x5ms mean_late=%.1fus max_late=%.1fus over_1ms=%d\n",
           rt ? "time-constraint" : "default", j.kr, j.mean_us, j.max_us, j.over1ms);
}

static void procargs(int which, const char *name)
{
    int mib[3] = { CTL_KERN, which, getpid() };
    size_t len = 0xdeadbeef;
    errno = 0;
    int r = sysctl(mib, 3, NULL, &len, NULL, 0);
    printf("procargs %s: size probe r=%d errno=%d len=%zu\n", name, r, errno, len);
    if (r == 0 && len < (1 << 20)) {
        char *buf = malloc(len);
        errno = 0;
        r = sysctl(mib, 3, buf, &len, NULL, 0);
        printf("procargs %s: read r=%d errno=%d len=%zu\n", name, r, errno, len);
        free(buf);
    }
}

typedef id (*msg_id)(id, SEL);
static id session(void)
{
    Class c = objc_getClass("AVAudioSession");
    return c ? ((id (*)(Class, SEL))objc_msgSend)(c, sel_registerName("sharedInstance")) : NULL;
}
static long getl(id s, const char *n) { return ((long (*)(id, SEL))objc_msgSend)(s, sel_registerName(n)); }
static double getd(id s, const char *n) { return ((double (*)(id, SEL))objc_msgSend)(s, sel_registerName(n)); }

extern id AVAudioSessionCategoryPlayback;
extern id AVAudioSessionModeDefault;

static void session_case(void)
{
    id s = session(), err = NULL;
    if (!s) { printf("session: no AVAudioSession\n"); return; }
    bool ok = ((bool (*)(id, SEL, id, id, unsigned long, id *))objc_msgSend)(
        s, sel_registerName("setCategory:mode:options:error:"), AVAudioSessionCategoryPlayback,
        AVAudioSessionModeDefault, 1 /* MixWithOthers */, &err);
    printf("session inactive: setCategory=%d maxOut=%ld maxIn=%ld out=%ld rate=%.0f ioBuf=%.2fms\n",
           ok, getl(s, "maximumOutputNumberOfChannels"), getl(s, "maximumInputNumberOfChannels"),
           getl(s, "outputNumberOfChannels"), getd(s, "sampleRate"), getd(s, "IOBufferDuration") * 1000);
    ok = ((bool (*)(id, SEL, bool, id *))objc_msgSend)(s, sel_registerName("setActive:error:"), true, &err);
    printf("session active: setActive=%d maxOut=%ld maxIn=%ld out=%ld rate=%.0f ioBuf=%.2fms\n",
           ok, getl(s, "maximumOutputNumberOfChannels"), getl(s, "maximumInputNumberOfChannels"),
           getl(s, "outputNumberOfChannels"), getd(s, "sampleRate"), getd(s, "IOBufferDuration") * 1000);
    ((bool (*)(id, SEL, bool, unsigned long, id *))objc_msgSend)(
        s, sel_registerName("setActive:withOptions:error:"), false, 1, &err);
}

static void on_alarm(int sig) { (void)sig; printf("coremidi: timed out after 8 s\n"); fflush(stdout); _exit(3); }

static void coremidi_case(void)
{
    MIDIClientRef c = 0;
    signal(SIGALRM, on_alarm);
    alarm(8);
    OSStatus st = MIDIClientCreate(CFSTR("audio-rt"), NULL, NULL, &c);
    alarm(0);
    printf("coremidi: MIDIClientCreate=%d sources=%lu destinations=%lu devices=%lu\n", (int)st,
           (unsigned long)MIDIGetNumberOfSources(), (unsigned long)MIDIGetNumberOfDestinations(),
           (unsigned long)MIDIGetNumberOfDevices());
    if (c) MIDIClientDispose(c);
}

int main(int argc, char **argv)
{
    const char *only = argc > 1 ? argv[1] : NULL;
    setvbuf(stdout, NULL, _IOLBF, 0);
    printf("uid=%d\n", getuid());

    kern_return_t kr = mach_timebase_info(&tb);
    printf("timebase: kr=%d numer=%u denom=%u (1 ms = %llu units)\n", kr, tb.numer, tb.denom,
           (unsigned long long)ns_to_abs(1000000));

    uint64_t freq = 0;
    size_t sz = sizeof(freq);
    errno = 0;
    int r = sysctlbyname("hw.cpufrequency", &freq, &sz, NULL, 0);
    printf("cpufreq: hw.cpufrequency r=%d errno=%d value=%llu\n", r, errno, (unsigned long long)freq);

    kr = set_rt();
    struct thread_time_constraint_policy got;
    mach_msg_type_number_t cnt = THREAD_TIME_CONSTRAINT_POLICY_COUNT;
    boolean_t def = 0;
    kern_return_t kg = thread_policy_get(pthread_mach_thread_np(pthread_self()), THREAD_TIME_CONSTRAINT_POLICY,
                                         (thread_policy_t)&got, &cnt, &def);
    printf("rt-policy: set kr=%d get kr=%d default=%d period=%u computation=%u constraint=%u\n",
           kr, kg, def, got.period, got.computation, got.constraint);

    if (!only || !strcmp(only, "jitter")) {
        jitter(0);
        jitter(1);
    }

    procargs(KERN_PROCARGS, "KERN_PROCARGS");
    procargs(KERN_PROCARGS2, "KERN_PROCARGS2");

    char path[1024];
    uint32_t plen = sizeof(path);
    r = _NSGetExecutablePath(path, &plen);
    printf("execpath: r=%d path=%s\n", r, r == 0 ? path : "-");

    if (!only || !strcmp(only, "session"))
        session_case();
    if (!only || !strcmp(only, "coremidi"))
        coremidi_case();
    return 0;
}
