// iosurface-lookup: can one process find another's IOSurface by its ID (IOSurfaceLookup)?
// Firefox on macOS shows hardware-decoded video that way: the content process decodes with
// VideoToolbox into IOSurfaces created with kIOSurfaceIsGlobal, sends only the ID
// (SurfaceDescriptorMacIOSurface.surfaceId), and the compositor calls IOSurfaceLookup.
// iosc's clients pass Mach ports instead (IOSurfaceCreateMachPort).
//
//   iosurface-lookup serve <seconds>   create three surfaces, print their IDs, keep them alive:
//     plain   IOSurfaceCreate, BGRA, no kIOSurfaceIsGlobal
//     global  IOSurfaceCreate, BGRA, kIOSurfaceIsGlobal = true
//     vt      one H.264 frame encoded with VTCompressionSession, decoded with Firefox's output
//             configuration (AppleVTDecoder::CreateOutputConfiguration: NV12 video range,
//             kCVPixelBufferIOSurfacePropertiesKey = {kIOSurfaceIsGlobal: true})
//     then IOSurfaceLookup of each ID inside the same process
//     and a Mach port name for each (IOSurfaceCreateMachPort)
//   iosurface-lookup lookup <id>...    IOSurfaceLookup each ID, print size, format, first bytes
//   iosurface-lookup port <pid> <name> <id>...   (pairs) task_for_pid(pid), copy the send right
//     <name> out of that task (mach_port_extract_right, as Firefox's socket-channel broker moves
//     Mach rights), IOSurfaceLookupFromMachPort, then IOSurfaceLookup(<id>) while holding it
//
// Build:
//   CC="aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk"
//   $CC -O2 iosurface-lookup.c -o iosurface-lookup -framework IOSurface -framework CoreVideo \
//     -framework VideoToolbox -framework CoreMedia -framework CoreFoundation
//   ldid -S<x11/linux-build/build_info/firefox-ent.xml> iosurface-lookup
// Run as mobile, serve and lookup as two separate processes.
#include <CoreFoundation/CoreFoundation.h>
#include <CoreMedia/CoreMedia.h>
#include <CoreVideo/CoreVideo.h>
#include <IOSurface/IOSurfaceRef.h>
#include <VideoToolbox/VideoToolbox.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static CFNumberRef num(int v) { return CFNumberCreate(NULL, kCFNumberIntType, &v); }

static IOSurfaceRef make_surface(int global) {
  CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                       &kCFTypeDictionaryValueCallBacks);
  CFDictionarySetValue(d, kIOSurfaceWidth, num(64));
  CFDictionarySetValue(d, kIOSurfaceHeight, num(64));
  CFDictionarySetValue(d, kIOSurfaceBytesPerElement, num(4));
  CFDictionarySetValue(d, kIOSurfacePixelFormat, num('BGRA'));
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  if (global) CFDictionarySetValue(d, kIOSurfaceIsGlobal, kCFBooleanTrue);
#pragma clang diagnostic pop
  IOSurfaceRef s = IOSurfaceCreate(d);
  CFRelease(d);
  if (s) {
    IOSurfaceLock(s, 0, NULL);
    memset(IOSurfaceGetBaseAddress(s), global ? 0x47 : 0x50, 64 * 4);  // 'G' or 'P'
    IOSurfaceUnlock(s, 0, NULL);
  }
  return s;
}

static CMSampleBufferRef encoded;
static void enc_cb(void *r, void *f, OSStatus st, VTEncodeInfoFlags fl, CMSampleBufferRef sb) {
  if (st == noErr && sb) encoded = (CMSampleBufferRef)CFRetain(sb);
  else printf("encode callback: status %d\n", (int)st);
}
static CVPixelBufferRef decoded;
static void dec_cb(void *r, void *f, OSStatus st, VTDecodeInfoFlags fl, CVImageBufferRef img,
                   CMTime pts, CMTime dur) {
  if (st == noErr && img) decoded = (CVPixelBufferRef)CFRetain(img);
  else printf("decode callback: status %d\n", (int)st);
}

static IOSurfaceRef make_vt_surface(void) {
  const int W = 256, H = 256;
  VTCompressionSessionRef enc = NULL;
  OSStatus rv = VTCompressionSessionCreate(NULL, W, H, kCMVideoCodecType_H264, NULL, NULL, NULL,
                                           enc_cb, NULL, &enc);
  if (rv) { printf("VTCompressionSessionCreate: %d\n", (int)rv); return NULL; }
  CVPixelBufferRef src = NULL;
  CVPixelBufferCreate(NULL, W, H, kCVPixelFormatType_32BGRA, NULL, &src);
  CVPixelBufferLockBaseAddress(src, 0);
  memset(CVPixelBufferGetBaseAddress(src), 0x80, CVPixelBufferGetBytesPerRow(src) * H);
  CVPixelBufferUnlockBaseAddress(src, 0);
  rv = VTCompressionSessionEncodeFrame(enc, src, CMTimeMake(0, 30), kCMTimeInvalid, NULL, NULL,
                                       NULL);
  VTCompressionSessionCompleteFrames(enc, kCMTimeInvalid);
  if (rv || !encoded) { printf("encode failed: %d\n", (int)rv); return NULL; }

  // Firefox's output configuration (hardware path).
  int fmt = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  const void *ik[] = {kIOSurfaceIsGlobal}, *iv[] = {kCFBooleanTrue};
#pragma clang diagnostic pop
  CFDictionaryRef iosurf = CFDictionaryCreate(NULL, ik, iv, 1, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
  const void *ok[] = {kCVPixelBufferPixelFormatTypeKey, kCVPixelBufferIOSurfacePropertiesKey};
  const void *ov[] = {num(fmt), iosurf};
  CFDictionaryRef out = CFDictionaryCreate(NULL, ok, ov, 2, &kCFTypeDictionaryKeyCallBacks,
                                           &kCFTypeDictionaryValueCallBacks);
  VTDecompressionOutputCallbackRecord rec = {dec_cb, NULL};
  VTDecompressionSessionRef dec = NULL;
  rv = VTDecompressionSessionCreate(NULL, CMSampleBufferGetFormatDescription(encoded), NULL, out,
                                    &rec, &dec);
  if (rv) { printf("VTDecompressionSessionCreate: %d\n", (int)rv); return NULL; }
  rv = VTDecompressionSessionDecodeFrame(dec, encoded, 0, NULL, NULL);
  VTDecompressionSessionWaitForAsynchronousFrames(dec);
  if (rv || !decoded) { printf("decode failed: %d\n", (int)rv); return NULL; }
  IOSurfaceRef s = CVPixelBufferGetIOSurface(decoded);
  if (!s) printf("decoded buffer has no IOSurface\n");
  return s;
}

static void dump(const char *what, IOSurfaceRef s) {
  IOSurfaceLock(s, kIOSurfaceLockReadOnly, NULL);
  const unsigned char *b = IOSurfaceGetPlaneCount(s) ? IOSurfaceGetBaseAddressOfPlane(s, 0)
                                                     : IOSurfaceGetBaseAddress(s);
  printf("%s: found id=%u %zux%zu fmt=0x%08x first bytes %02x %02x %02x %02x\n", what,
         IOSurfaceGetID(s), IOSurfaceGetWidth(s), IOSurfaceGetHeight(s),
         IOSurfaceGetPixelFormat(s), b[0], b[1], b[2], b[3]);
  IOSurfaceUnlock(s, kIOSurfaceLockReadOnly, NULL);
}

static void show(const char *name, IOSurfaceRef s) {
  if (!s) { printf("%-6s NULL\n", name); return; }
  printf("%-6s id=%u port=%u %zux%zu fmt=0x%08x planes=%zu\n", name, IOSurfaceGetID(s),
         IOSurfaceCreateMachPort(s), IOSurfaceGetWidth(s), IOSurfaceGetHeight(s),
         IOSurfaceGetPixelFormat(s), IOSurfaceGetPlaneCount(s));
}

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IONBF, 0);
  if (argc >= 3 && !strcmp(argv[1], "serve")) {
    IOSurfaceRef p = make_surface(0), g = make_surface(1), v = make_vt_surface();
    show("plain", p); show("global", g); show("vt", v);
    IOSurfaceRef all[] = {p, g, v};
    for (int i = 0; i < 3; i++) {
      if (!all[i]) continue;
      IOSurfaceRef l = IOSurfaceLookup(IOSurfaceGetID(all[i]));
      printf("same-process lookup %u: %s\n", IOSurfaceGetID(all[i]), l ? "found" : "NULL");
      if (l) CFRelease(l);
    }
    sleep(atoi(argv[2]));
    return 0;
  }
  if (argc >= 3 && !strcmp(argv[1], "lookup")) {
    for (int i = 2; i < argc; i++) {
      IOSurfaceID id = (IOSurfaceID)strtoul(argv[i], NULL, 0);
      IOSurfaceRef s = IOSurfaceLookup(id);
      if (!s) { printf("lookup %u: NULL\n", id); continue; }
      char what[32];
      snprintf(what, sizeof what, "lookup %u", id);
      dump(what, s);
      CFRelease(s);
    }
    return 0;
  }
  if (argc >= 5 && !strcmp(argv[1], "port")) {
    task_t task;
    kern_return_t kr = task_for_pid(mach_task_self(), atoi(argv[2]), &task);
    if (kr) { printf("task_for_pid: %s\n", mach_error_string(kr)); return 1; }
    for (int i = 3; i + 1 < argc; i += 2) {
      mach_port_name_t name = (mach_port_name_t)strtoul(argv[i], NULL, 0);
      IOSurfaceID id = (IOSurfaceID)strtoul(argv[i + 1], NULL, 0);
      mach_port_t right = MACH_PORT_NULL;
      mach_msg_type_name_t type;
      kr = mach_port_extract_right(task, name, MACH_MSG_TYPE_COPY_SEND, &right, &type);
      if (kr) { printf("extract %u: %s\n", name, mach_error_string(kr)); continue; }
      IOSurfaceRef s = IOSurfaceLookupFromMachPort(right);
      mach_port_deallocate(mach_task_self(), right);
      if (!s) { printf("port %u: IOSurfaceLookupFromMachPort NULL\n", name); continue; }
      char what[48];
      snprintf(what, sizeof what, "port %u", name);
      dump(what, s);
      IOSurfaceRef l = IOSurfaceLookup(id);
      printf("  then IOSurfaceLookup(%u) in this process: %s\n", id, l ? "found" : "NULL");
      if (l) CFRelease(l);
      CFRelease(s);
    }
    return 0;
  }
  fprintf(stderr, "usage: %s serve <seconds> | lookup <id>... | port <pid> <name> <id>...\n", argv[0]);
  return 2;
}
