# VideoToolbox (hardware video decoding)

**Short version:** H.264 and HEVC decode in hardware; VP9 too, but only with the
`allow-alternate-video-decoder-selection` entitlement; no AV1 on the M1. The hardware keys work
on iOS 16 despite the SDK; the "using hardware" query isn't answered, so use
`VTIsHardwareDecodeSupported`.

Measured on iPad13,16 (M1), iOS 16.6, 2026-12-01. Probe:
`x11/linux-build/probes-ios-platform/vtkeys.c`, results in `vtkeys-results-2026-12-01.txt`.

## Codecs

`VTIsHardwareDecodeSupported`: H.264 yes, HEVC yes, AV1 **no**, VP9 **only for a process
signed with `com.apple.coremedia.allow-alternate-video-decoder-selection`**. Without that key a
VP9 decoder session fails with -12906 (`kVTCouldNotFindVideoDecoderErr`). Isolated on
2026-12-02: the GPU entitlements plus only that key give VP9 = 1, without it 0. The key also
works spelled `com.apple.developer.coremedia.allow-alternate-video-decoder-selection`, which is
how the YouTube app has it; Ladybird (`build_info/ladybird-ent.xml`) and Firefox from `+ios5`
(`build_info/firefox-ent.xml`) use the `com.apple.coremedia…` spelling. Source: `jg-vt.c`,
`jg-vt-results-2026-12-02.txt`.

- **Unverified:** that AV1 is missing because the M1 has no AV1 decoder (it came with M3/A17
  Pro): the probe shows only the answer 0 and that no `av01` session opens.
- **Unverified:** HEVC decoding itself: no HEVC session was created.

`VTRegisterSupplementalVideoDecoderIfAvailable` (macOS's way to enable VP9/AV1) doesn't exist on
iOS 16.

## Hardware-selection keys

`kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder` and `…Require…`, and the
encoder's equivalents, are exported and honoured on iOS 16.6 although the Xcode 27.2 SDK dates
them iOS 17/17.4 (`sdk-availability.md`). Decoder sessions for VP9 and H.264 open with
`RequireHardwareAcceleratedVideoDecoder`, which VideoToolbox refuses when no hardware decoder
takes the format: proof they decode in hardware. The refusal is real: a ProRes (`apch`)
session opens with no specification or with Enable, and fails -12906 with Require (`jg-vt`).

- `kVTDecompressionPropertyKey_UsingHardwareAcceleratedVideoDecoder` is **not answered** on a
  decoder session (-12900, `kVTPropertyNotSupportedErr`). Use `VTIsHardwareDecodeSupported`
  for the codec, or open the session with the Require key.
- `kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder` is answered (`true` for
  H.264).

## Where the work happens

Decoding runs outside the process: mediaserverd uses 16-24% of a core during 1080p-2160p60 VP9
playback, for the YouTube app and for Firefox alike (`x11/docs/handoff/firefox.md`, benchmark).
