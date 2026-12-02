// jg-vt: extends vtkeys.c to check three VideoToolbox statements that vtkeys.c alone doesn't prove:
//  (1) VP9 needs com.apple.coremedia.allow-alternate-video-decoder-selection AND nothing else:
//      signed with iosc-gpu-client-ent.xml + only that key (jg-vt-ent-gpu-altsel.xml), vs plain, vs gpu.
//  (2) the Enable/Require decoder keys are "honoured": for codecs with only a software decoder (or none),
//      a session with Require... must fail where one with no spec succeeds. Codecs tried: mp4v, jpeg, mjpb,
//      H.263 (s263), ProRes (apch), VP8-less fourccs, plus H.264 as control.
//  (3) VTIsHardwareDecodeSupported for those codecs.
// Build: CC="aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -isysroot ~/cctools/SDK/iPhoneOS.sdk"
//   $CC jg-vt.c -o jg-vt -framework VideoToolbox -framework CoreMedia -framework CoreFoundation
//   copies signed: ldid -S jg-vt-plain | ldid -S<iosc-gpu-client-ent.xml> | ldid -S<jg-vt-ent-gpu-altsel.xml>
// Run as mobile from /var/jb/var/mobile/tmp/jg/.
#include <CoreFoundation/CoreFoundation.h>
#include <CoreMedia/CoreMedia.h>
#include <VideoToolbox/VideoToolbox.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

static void *vt;

static CFStringRef key(const char *name) {
  CFStringRef *p = (CFStringRef *)dlsym(vt, name);
  char buf[256] = "";
  if (p && *p) CFStringGetCString(*p, buf, sizeof buf, kCFStringEncodingUTF8);
  printf("  %-70s %s%s%s\n", name, p ? "present = \"" : "ABSENT", buf, p ? "\"" : "");
  return p ? *p : NULL;
}

static CFDictionaryRef dict1(CFStringRef k, CFTypeRef v) {
  const void *ks[] = {k}, *vs[] = {v};
  return CFDictionaryCreate(NULL, ks, vs, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

static CMFormatDescriptionRef vp9_format(void) {
  // vpcC: version 1, flags 0, profile 0, level 41, 8-bit 4:2:0 video range, BT.709, no init data.
  static const uint8_t vpcc[] = {1, 0, 0, 0, 0, 41, (8 << 4) | (1 << 1) | 0, 1, 1, 1, 0, 0};
  CFDataRef data = CFDataCreate(NULL, vpcc, sizeof vpcc);
  CFDictionaryRef atoms = dict1(CFSTR("vpcC"), data);
  CFDictionaryRef ext = dict1(kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms, atoms);
  CMFormatDescriptionRef fmt = NULL;
  OSStatus rv = CMVideoFormatDescriptionCreate(NULL, kCMVideoCodecType_VP9, 1920, 1080, ext, &fmt);
  if (rv) printf("  VP9 format description: %d\n", (int)rv);
  return fmt;
}

static CMFormatDescriptionRef h264_format(void) {
  // A 1920x1080 High-profile SPS/PPS (from an x264 stream).
  static const uint8_t sps[] = {0x67, 0x64, 0x00, 0x28, 0xac, 0xd9, 0x40, 0x78, 0x02, 0x27, 0xe5, 0xc0,
                                0x44, 0x00, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x03, 0x00, 0xf0, 0x3c,
                                0x60, 0xc6, 0x58};
  static const uint8_t pps[] = {0x68, 0xeb, 0xe3, 0xcb, 0x22, 0xc0};
  const uint8_t *sets[] = {sps, pps};
  size_t sizes[] = {sizeof sps, sizeof pps};
  CMFormatDescriptionRef fmt = NULL;
  OSStatus rv = CMVideoFormatDescriptionCreateFromH264ParameterSets(NULL, 2, sets, sizes, 4, &fmt);
  if (rv) printf("  H.264 format description: %d\n", (int)rv);
  return fmt;
}

static void cb(void *a, void *b, OSStatus s, VTDecodeInfoFlags f, CVImageBufferRef i, CMTime t, CMTime d) {}

static CMFormatDescriptionRef bare_format(uint32_t codec) {
  CMFormatDescriptionRef fmt = NULL;
  OSStatus rv = CMVideoFormatDescriptionCreate(NULL, codec, 1280, 720, NULL, &fmt);
  return rv ? NULL : fmt;
}
static OSStatus sess(CMFormatDescriptionRef fmt, CFStringRef k) {
  CFDictionaryRef spec = k ? dict1(k, kCFBooleanTrue) : NULL;
  VTDecompressionOutputCallbackRecord rec = {cb, NULL};
  VTDecompressionSessionRef s = NULL;
  OSStatus rv = VTDecompressionSessionCreate(NULL, fmt, spec, NULL, &rec, &s);
  if (s) { VTDecompressionSessionInvalidate(s); CFRelease(s); }
  if (spec) CFRelease(spec);
  return rv;
}
int main(void) {
  vt = dlopen("/System/Library/Frameworks/VideoToolbox.framework/VideoToolbox", RTLD_NOW);
  CFStringRef en = key("kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder");
  CFStringRef rq = key("kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder");
  printf("\nVP9 / AV1 / H.264 / HEVC VTIsHardwareDecodeSupported: %d %d %d %d\n",
         VTIsHardwareDecodeSupported(kCMVideoCodecType_VP9), VTIsHardwareDecodeSupported('av01'),
         VTIsHardwareDecodeSupported(kCMVideoCodecType_H264), VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC));
  printf("\nbare-format decoder sessions (create result; 0 = ok): fourcc  isHWSupported  none  Enable  Require\n");
  struct { const char *n; uint32_t c; } codecs[] = {
    {"mp4v", 'mp4v'}, {"jpeg", 'jpeg'}, {"mjpa", 'mjpa'}, {"mjpb", 'mjpb'}, {"s263", 's263'}, {"apch", 'apch'},
    {"avc1", 'avc1'}, {"hvc1", 'hvc1'}, {"vp09", 'vp09'}, {"av01", 'av01'}, {"vp08", 'vp08'}, {"div3", 'div3'}, {"dvc ", 'dvc '}};
  for (unsigned i = 0; i < sizeof codecs / sizeof *codecs; i++) {
    CMFormatDescriptionRef f = bare_format(codecs[i].c);
    if (!f) { printf("  %s: no format description\n", codecs[i].n); continue; }
    printf("  %s  hw=%d  none %6d  Enable %6d  Require %6d\n", codecs[i].n, VTIsHardwareDecodeSupported(codecs[i].c),
           (int)sess(f, NULL), en ? (int)sess(f, en) : 99999, rq ? (int)sess(f, rq) : 99999);
  }
  return 0;
}
