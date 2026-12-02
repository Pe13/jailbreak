// vtkeys: are VideoToolbox's hardware-selection keys (public from iOS 17 / 17.4) present and
// working on iOS 16? Looks each constant up with dlsym, prints its value, then uses it:
// decoder sessions (VP9, H.264) with Enable/Require hardware specifications and the
// UsingHardwareAcceleratedVideoDecoder property; an H.264 encoder session likewise.
// Sign with build_info/firefox-ent.xml (VP9 needs allow-alternate-video-decoder-selection).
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

static void decoder(const char *codec, CMFormatDescriptionRef fmt, const char *spec_name, CFStringRef spec_key,
                    CFStringRef using_hw) {
  CFDictionaryRef spec = spec_key ? dict1(spec_key, kCFBooleanTrue) : NULL;
  VTDecompressionOutputCallbackRecord rec = {cb, NULL};
  VTDecompressionSessionRef s = NULL;
  OSStatus rv = VTDecompressionSessionCreate(NULL, fmt, spec, NULL, &rec, &s);
  printf("  %-5s decoder, spec %-28s create %6d", codec, spec_name, (int)rv);
  if (!rv && using_hw) {
    CFBooleanRef hw = NULL;
    OSStatus q = VTSessionCopyProperty(s, using_hw, NULL, &hw);
    printf("  UsingHardware query %6d -> %s", (int)q, q ? "-" : (hw == kCFBooleanTrue ? "true" : "false"));
  }
  printf("\n");
  if (s) { VTDecompressionSessionInvalidate(s); CFRelease(s); }
  if (spec) CFRelease(spec);
}

static void encoder(const char *spec_name, CFStringRef spec_key, CFStringRef using_hw) {
  CFDictionaryRef spec = spec_key ? dict1(spec_key, kCFBooleanTrue) : NULL;
  VTCompressionSessionRef s = NULL;
  OSStatus rv = VTCompressionSessionCreate(NULL, 1920, 1080, kCMVideoCodecType_H264, spec, NULL, NULL, NULL, NULL, &s);
  printf("  H.264 encoder, spec %-28s create %6d", spec_name, (int)rv);
  if (!rv && using_hw) {
    CFBooleanRef hw = NULL;
    OSStatus q = VTSessionCopyProperty(s, using_hw, NULL, &hw);
    printf("  UsingHardware query %6d -> %s", (int)q, q ? "-" : (hw == kCFBooleanTrue ? "true" : "false"));
  }
  printf("\n");
  if (s) { VTCompressionSessionInvalidate(s); CFRelease(s); }
  if (spec) CFRelease(spec);
}

int main(void) {
  vt = dlopen("/System/Library/Frameworks/VideoToolbox.framework/VideoToolbox", RTLD_NOW);
  printf("VideoToolbox %s\n\nSymbols:\n", vt ? "loaded" : dlerror());
  if (!vt) return 1;
  CFStringRef dEnable = key("kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder");
  CFStringRef dRequire = key("kVTVideoDecoderSpecification_RequireHardwareAcceleratedVideoDecoder");
  CFStringRef dUsing = key("kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder");
  CFStringRef eEnable = key("kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder");
  CFStringRef eRequire = key("kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder");
  CFStringRef eUsing = key("kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder");
  key("kVTVideoEncoderSpecification_EnableLowLatencyRateControl");
  printf("  %-70s %s\n", "VTRegisterSupplementalVideoDecoderIfAvailable (function)",
         dlsym(vt, "VTRegisterSupplementalVideoDecoderIfAvailable") ? "present" : "ABSENT");
  printf("  VTIsHardwareDecodeSupported: VP9 %d, H.264 %d, HEVC %d, AV1 %d\n",
         VTIsHardwareDecodeSupported(kCMVideoCodecType_VP9), VTIsHardwareDecodeSupported(kCMVideoCodecType_H264),
         VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC), VTIsHardwareDecodeSupported('av01'));

  printf("\nSessions (0 = ok; -12900 kVTPropertyNotSupportedErr, -12911 kVTVideoDecoderNotAvailableNowErr,\n"
         "-12906 kVTCouldNotFindVideoDecoderErr, -12908 kVTCouldNotFindVideoEncoderErr):\n");
  CFStringRef usingD = dUsing ? dUsing : CFSTR("UsingHardwareAcceleratedVideoDecoder");
  CMFormatDescriptionRef vp9 = vp9_format(), h264 = h264_format();
  const char *names[] = {"none", "EnableHardware", "RequireHardware"};
  CFStringRef dspec[] = {NULL, dEnable, dRequire};
  for (int i = 0; i < 3; i++) {
    if (i && !dspec[i]) continue;
    if (vp9) decoder("VP9", vp9, names[i], dspec[i], usingD);
    if (h264) decoder("H.264", h264, names[i], dspec[i], usingD);
  }
  CFStringRef usingE = eUsing ? eUsing : CFSTR("UsingHardwareAcceleratedVideoEncoder");
  CFStringRef espec[] = {NULL, eEnable, eRequire};
  for (int i = 0; i < 3; i++) {
    if (i && !espec[i]) continue;
    encoder(names[i], espec[i], usingE);
  }
  return 0;
}
