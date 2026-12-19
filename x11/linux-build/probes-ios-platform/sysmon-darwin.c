/* sysmon-darwin: where a desktop system monitor (Noctalia's, which reads Linux /proc and /sys)
 * can get CPU, memory, swap, load, network, disk, CPU frequency, temperature and GPU figures on
 * iOS, and which of them work from a fakesigned process as mobile. Written for Noctalia's
 * Darwin backend (x11/docs/handoff/niri-noctalia.md, Session 12).
 *
 *   sysmon-darwin            one pass over every source, one line per case
 *   sysmon-darwin load N     same, then N one-second CPU and network samples (run a load
 *                            beside it to see the numbers move)
 *
 * Sources tried: host_processor_info(PROCESSOR_CPU_LOAD_INFO), host_statistics64(HOST_VM_INFO64),
 * sysctl hw.memsize / vm.swapusage / hw.cpufrequency / hw.perflevel*, getloadavg,
 * sysctl NET_RT_IFLIST2 (64-bit if_data64 counters), getmntinfo + statfs, IOHIDEventSystemClient
 * temperature services (usage page 0xff00, usage 5, event type 15), the IORegistry
 * AppleSmartBattery "Temperature" and IOGPU (or IOAccelerator) "PerformanceStatistics".
 *
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 sysmon-darwin.c -framework CoreFoundation -framework IOKit -o sysmon-darwin
 *        ldid -S<ent.xml> sysmon-darwin  (the results name the entitlement file used)
 * The IOHID event-system calls are private (exported by IOKit, no header in the SDK); the
 * prototypes below are the ones Chromium's m1_sensors_mac.mm and gopsutil use on macOS. */
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <errno.h>
#include <mach/mach.h>
#include <mach/mach_host.h>
#include <net/if.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <unistd.h>

#ifndef RTM_IFINFO2
#define RTM_IFINFO2 0x12 /* net/route.h, missing from the iOS SDK */
#endif

typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEvent *IOHIDEventRef;
IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef);
int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef, CFDictionaryRef);
CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef, CFStringRef);
double IOHIDEventGetFloatValue(IOHIDEventRef, int32_t);
#define kIOHIDEventTypeTemperature 15

static void cpu(int quiet, unsigned long long *busy, unsigned long long *total) {
  natural_t n = 0;
  processor_info_array_t info = NULL;
  mach_msg_type_number_t cnt = 0;
  kern_return_t kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &n, &info, &cnt);
  if (kr != KERN_SUCCESS) {
    printf("cpu host_processor_info: kr=%d\n", kr);
    return;
  }
  unsigned long long b = 0, t = 0;
  for (natural_t i = 0; i < n; i++) {
    unsigned *c = (unsigned *)&info[i * CPU_STATE_MAX];
    unsigned long long tt = (unsigned long long)c[CPU_STATE_USER] + c[CPU_STATE_SYSTEM] + c[CPU_STATE_NICE] + c[CPU_STATE_IDLE];
    b += tt - c[CPU_STATE_IDLE];
    t += tt;
    if (!quiet)
      printf("cpu core %u: user=%u system=%u nice=%u idle=%u\n", i, c[CPU_STATE_USER], c[CPU_STATE_SYSTEM], c[CPU_STATE_NICE], c[CPU_STATE_IDLE]);
  }
  vm_deallocate(mach_task_self(), (vm_address_t)info, cnt * sizeof(integer_t));
  if (!quiet) printf("cpu host_processor_info: ok, %u cores\n", n);
  *busy = b;
  *total = t;
}

static void mem(void) {
  uint64_t memsize = 0;
  size_t len = sizeof memsize;
  int r = sysctlbyname("hw.memsize", &memsize, &len, NULL, 0);
  printf("mem hw.memsize: r=%d errno=%d value=%llu MiB\n", r, r ? errno : 0, (unsigned long long)(memsize >> 20));
  vm_size_t page = 0;
  host_page_size(mach_host_self(), &page);
  vm_statistics64_data_t vm;
  mach_msg_type_number_t cnt = HOST_VM_INFO64_COUNT;
  kern_return_t kr = host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&vm, &cnt);
  if (kr != KERN_SUCCESS) {
    printf("mem host_statistics64: kr=%d\n", kr);
  } else {
    unsigned long long p = page;
    printf("mem host_statistics64: ok, page=%llu free=%llu active=%llu inactive=%llu wired=%llu speculative=%llu "
           "purgeable=%llu internal=%llu external=%llu compressor=%llu (MiB)\n",
           p, vm.free_count * p >> 20, vm.active_count * p >> 20, vm.inactive_count * p >> 20, vm.wire_count * p >> 20,
           vm.speculative_count * p >> 20, vm.purgeable_count * p >> 20, vm.internal_page_count * p >> 20,
           vm.external_page_count * p >> 20, vm.compressor_page_count * p >> 20);
    unsigned long long used = ((unsigned long long)vm.internal_page_count - vm.purgeable_count + vm.wire_count + vm.compressor_page_count) * p;
    printf("mem used (app + wired + compressed) = %llu MiB of %llu MiB\n", used >> 20, (unsigned long long)(memsize >> 20));
  }
  struct xsw_usage sw;
  len = sizeof sw;
  r = sysctlbyname("vm.swapusage", &sw, &len, NULL, 0);
  printf("mem vm.swapusage: r=%d errno=%d total=%llu used=%llu MiB\n", r, r ? errno : 0,
         r ? 0ULL : (unsigned long long)(sw.xsu_total >> 20), r ? 0ULL : (unsigned long long)(sw.xsu_used >> 20));
}

static void sysctl_u64(const char *name) {
  uint64_t v = 0;
  size_t len = sizeof v;
  int r = sysctlbyname(name, &v, &len, NULL, 0);
  printf("sysctl %s: r=%d errno=%d value=%llu (len %zu)\n", name, r, r ? errno : 0, (unsigned long long)v, len);
}

static int net(int quiet, unsigned long long *rx, unsigned long long *tx) {
  int mib[6] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
  size_t len = 0;
  if (sysctl(mib, 6, NULL, &len, NULL, 0) != 0) {
    printf("net NET_RT_IFLIST2 size: errno=%d\n", errno);
    return -1;
  }
  char *buf = malloc(len);
  if (sysctl(mib, 6, buf, &len, NULL, 0) != 0) {
    printf("net NET_RT_IFLIST2: errno=%d\n", errno);
    free(buf);
    return -1;
  }
  *rx = *tx = 0;
  for (char *p = buf; p < buf + len;) {
    struct if_msghdr *ifm = (struct if_msghdr *)p;
    if (ifm->ifm_type == RTM_IFINFO2) {
      struct if_msghdr2 *m2 = (struct if_msghdr2 *)p;
      char name[IF_NAMESIZE] = "?";
      if_indextoname(m2->ifm_index, name);
      if (!quiet && (m2->ifm_data.ifi_ibytes || m2->ifm_data.ifi_obytes))
        printf("net %s: type=%u rx=%llu tx=%llu flags=0x%x\n", name, m2->ifm_data.ifi_type,
               (unsigned long long)m2->ifm_data.ifi_ibytes, (unsigned long long)m2->ifm_data.ifi_obytes, m2->ifm_flags);
      if (strncmp(name, "en", 2) == 0) {
        *rx += m2->ifm_data.ifi_ibytes;
        *tx += m2->ifm_data.ifi_obytes;
      }
    }
    p += ifm->ifm_msglen;
  }
  free(buf);
  return 0;
}

static void disks(void) {
  struct statfs *m = NULL;
  int n = getmntinfo(&m, MNT_NOWAIT);
  printf("disk getmntinfo: %d mounts\n", n);
  for (int i = 0; i < n; i++)
    printf("disk %s on %s (%s) flags=0x%x blocks=%llu bsize=%u free=%llu avail=%llu\n", m[i].f_mntfromname,
           m[i].f_mntonname, m[i].f_fstypename, m[i].f_flags, (unsigned long long)m[i].f_blocks, m[i].f_bsize,
           (unsigned long long)m[i].f_bfree, (unsigned long long)m[i].f_bavail);
}

static void cfnum(const char *what, CFTypeRef v) {
  double d = 0;
  if (v && CFGetTypeID(v) == CFNumberGetTypeID() && CFNumberGetValue(v, kCFNumberDoubleType, &d))
    printf("%s = %g\n", what, d);
  else
    printf("%s: %s\n", what, v ? "not a number" : "absent");
}

static void hid_temps(void) {
  IOHIDEventSystemClientRef c = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
  if (!c) {
    printf("temp IOHIDEventSystemClientCreate: NULL\n");
    return;
  }
  int page = 0xff00, usage = 5;
  CFNumberRef np = CFNumberCreate(NULL, kCFNumberIntType, &page), nu = CFNumberCreate(NULL, kCFNumberIntType, &usage);
  const void *k[] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")}, *v[] = {np, nu};
  CFDictionaryRef match = CFDictionaryCreate(NULL, k, v, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
  IOHIDEventSystemClientSetMatching(c, match);
  CFArrayRef svcs = IOHIDEventSystemClientCopyServices(c);
  CFIndex n = svcs ? CFArrayGetCount(svcs) : -1;
  printf("temp IOHID services matching 0xff00/5: %ld\n", (long)n);
  for (CFIndex i = 0; i < n; i++) {
    IOHIDServiceClientRef s = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(svcs, i);
    CFTypeRef name = IOHIDServiceClientCopyProperty(s, CFSTR("Product"));
    char nm[128] = "?";
    if (name && CFGetTypeID(name) == CFStringGetTypeID()) CFStringGetCString(name, nm, sizeof nm, kCFStringEncodingUTF8);
    IOHIDEventRef e = IOHIDServiceClientCopyEvent(s, kIOHIDEventTypeTemperature, 0, 0);
    if (e) {
      printf("temp sensor '%s' = %.2f C\n", nm, IOHIDEventGetFloatValue(e, kIOHIDEventTypeTemperature << 16));
      CFRelease(e);
    } else {
      printf("temp sensor '%s': no event\n", nm);
    }
    if (name) CFRelease(name);
  }
  if (svcs) CFRelease(svcs);
}

static void ioreg(void) {
  io_service_t b = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSmartBattery"));
  printf("ioreg AppleSmartBattery: %s\n", b ? "found" : "absent");
  if (b) {
    CFTypeRef t = IORegistryEntryCreateCFProperty(b, CFSTR("Temperature"), NULL, 0);
    cfnum("ioreg AppleSmartBattery Temperature (centi-C)", t);
    if (t) CFRelease(t);
    IOObjectRelease(b);
  }
  const char *classes[] = {"IOAccelerator", "IOGPU"};
  for (unsigned ci = 0; ci < 2; ci++) {
  io_iterator_t it = 0;
  kern_return_t kr = IOServiceGetMatchingServices(MACH_PORT_NULL, IOServiceMatching(classes[ci]), &it);
  printf("ioreg matching %s: kr=%d\n", classes[ci], kr);
  io_object_t o;
  while (kr == KERN_SUCCESS && (o = IOIteratorNext(it))) {
    io_name_t cls;
    IOObjectGetClass(o, cls);
    CFTypeRef ps = IORegistryEntryCreateCFProperty(o, CFSTR("PerformanceStatistics"), NULL, 0);
    printf("ioreg %s PerformanceStatistics: %s\n", cls, ps ? "present" : "absent");
    if (ps && CFGetTypeID(ps) == CFDictionaryGetTypeID()) {
      const char *keys[] = {"Device Utilization %", "Renderer Utilization %", "Tiler Utilization %",
                            "In use system memory", "Alloc system memory", "Allocated PB Size"};
      for (unsigned i = 0; i < sizeof keys / sizeof *keys; i++) {
        CFStringRef ks = CFStringCreateWithCString(NULL, keys[i], kCFStringEncodingUTF8);
        char what[128];
        snprintf(what, sizeof what, "ioreg   %s", keys[i]);
        cfnum(what, CFDictionaryGetValue(ps, ks));
        CFRelease(ks);
      }
    }
    if (ps) CFRelease(ps);
    IOObjectRelease(o);
  }
  if (it) IOObjectRelease(it);
  }
}

int main(int argc, char **argv) {
  printf("uid=%d\n", getuid());
  unsigned long long b0 = 0, t0 = 0, rx0 = 0, tx0 = 0;
  cpu(0, &b0, &t0);
  mem();
  double la[3];
  int r = getloadavg(la, 3);
  printf("load getloadavg: r=%d %.2f %.2f %.2f\n", r, la[0], la[1], la[2]);
  sysctl_u64("hw.cpufrequency");
  sysctl_u64("hw.cpufrequency_max");
  sysctl_u64("hw.nperflevels");
  sysctl_u64("hw.perflevel0.physicalcpu");
  sysctl_u64("hw.perflevel1.physicalcpu");
  sysctl_u64("hw.tbfrequency");
  net(0, &rx0, &tx0);
  disks();
  hid_temps();
  ioreg();
  if (argc > 2 && strcmp(argv[1], "load") == 0) {
    int n = atoi(argv[2]);
    for (int i = 0; i < n; i++) {
      sleep(1);
      unsigned long long b1 = 0, t1 = 0, rx1 = 0, tx1 = 0;
      cpu(1, &b1, &t1);
      net(1, &rx1, &tx1);
      printf("sample %d: cpu %.1f%% en rx %llu B/s tx %llu B/s\n", i, t1 > t0 ? 100.0 * (b1 - b0) / (t1 - t0) : -1.0,
             rx1 - rx0, tx1 - tx0);
      b0 = b1, t0 = t1, rx0 = rx1, tx0 = tx1;
    }
  }
  return 0;
}
