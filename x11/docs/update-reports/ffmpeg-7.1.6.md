# ffmpeg 7.1.5 -> 7.1.6

Status: committed
Date: 2026-12-16  Commit: see `git log -- x11/docs/update-reports/ffmpeg-7.1.6.md`

## Why
FFmpeg 7.1.6 (2026-12-01) is a fix release with about 1300 changes, mostly memory-safety fixes in
decoders, (de)muxers and filters. FFmpeg's own security page has no 7.1.6 section yet, so the CVE
count comes from Debian, which ships the same version: 187 CVEs from 2026 marked fixed in 7.1.6.
- Worst one I looked up: CVE-2026-70632 (heap overwrite in the CineForm decoder from a crafted AVI,
  possible code execution; NVD rates it high, 7.8 and 8.5).
- Others: CVE-2026-64830 (VobSub subtitles, heap overflow), CVE-2026-58049 (RASC decoder),
  CVE-2026-66038, -70629, -70630, -70631 (leftover memory leaks into decoded pictures).
- **Not fixed by 7.1.6:** Debian still lists 50 CVEs from 2026 as open in it. Many are in filters,
  and many of their descriptions say "through 9.1".

Behaviour changes in upstream's changelog (not regressions):
- HTTP cookies are matched strictly by host and path, and Secure cookies are not sent over plain HTTP.
- HLS playlists can only point to allowed protocols; RTSP redirects are limited and drop the login
  when they go to another host.
- `ffmpeg` refuses a negative `-t`, and stops reading the keyboard if stdin is closed.
- Many malformed files that used to be accepted are now rejected.

Sources: the `Changelog` file in the [7.1.6 tarball](https://ffmpeg.org/releases/ffmpeg-7.1.6.tar.xz),
<https://ffmpeg.org/security.html>, <https://security-tracker.debian.org/tracker/source-package/ffmpeg>,
<https://nvd.nist.gov/vuln/detail/CVE-2026-70632>.

## What changed here
- `recipes/ffmpeg.mk`: version 7.1.6, revision `+ios1`. New entries in `ffmpeg.changelog` and
  `libavcodec61.changelog`. There are no port patches. The recipe pins no checksum; I checked the
  tarball's signature against the release key from ffmpeg.org (SHA-256 `d1406dea139dba8b99409d78222272fe25fe30cc5dad7e11c70874f45e4ed17f`).
- 15 debs at `7.1.6+ios1`: `ffmpeg`, the 7 libraries and their 7 `-dev` packages. The
  `7.1.5+ios3` debs are still in `build_dist`.
- Same as 7.1.5: file lists, library names (sonames), exported symbols, enabled components and
  external libraries. The public headers changed only in comments and the version string. No
  features lost or gained.
- Dependents: none rebuilt, none waiting. kf6-filemetadata, libffmpegthumbnailer5, mixxx, mpv and
  ladybird link the libraries dynamically under the same names, and none pins a version.
  libchromaprint1 doesn't use FFmpeg at all.

## Tests on the iPad
Same scripts on 7.1.5+ios3 and 7.1.6+ios1, with sample files I generated.

| Test | Result |
|---|---|
| `ffprobe` and full decode of H.264, HEVC 10-bit, VP9, AV1 (dav1d), MPEG-2, ProRes, MJPEG, CineForm, AAC, AC-3, Opus, Vorbis, MP2, MP3, FLAC, PNG, TIFF | identical checksums |
| Filters (scale, flip, sharpen, frame rate, resample, volume, tempo), remux to MKV, MPEG-4 encode | identical |
| Apple hardware: H.264 and HEVC decode, AAC decode | identical checksums |
| Apple hardware: H.264 and HEVC encode | works, same frame counts |
| HLS from file and over HTTP, MP4 over HTTP, a PNG over HTTPS | identical |
| `ffmpegthumbnailer` (4 videos), `kfilemetadata_dump6` (2 videos) | identical |
| Mixxx without a window: opens an m4a through FFmpeg | same; reports the new version |
| Headless Firefox: H.264, VP9, AV1, AAC, MP3, FLAC | all load |
| New crash reports | none |

- **Hardware video ran on a test copy** of `ffmpeg` signed with the GPU entitlements. The packaged
  program can't do it, before or after (see below).
- **Firefox says little about this update.** It loads our libavcodec, but its log shows Apple's
  decoder doing the H.264. One H.264 picture differed after the update, so I put 7.1.5 back and
  repeated the test: the first picture after loading varies from run to run on both versions, and
  the later ones match. Not a regression.

Not tested: playing a track in Mixxx (only opening it), Luciole's window, mpv (it can't be
installed: `libass9` isn't available to apt on the iPad), Ladybird (not installed), and the
vulnerabilities themselves.

7.1.6+ios1 stays installed. My test files are deleted and nothing I started is still running.

## For the owner
Nothing needed for this update. Two older problems I noticed and left alone:
- `ffmpeg -hwaccel videotoolbox` and the `h264_videotoolbox` / `hevc_videotoolbox` encoders fail in
  the packaged `ffmpeg`. They worked once I signed it with `iosc-gpu-client-ent.xml` instead of
  `general.xml`, so this looks like a signing change in the recipe.
- `mpv` can't be installed from the LAN repo, because `libass9` is missing.

To go back, copy the eight `7.1.5+ios3` debs (`ffmpeg` and the seven libraries) from
`build_dist/iphoneos-arm64-rootless/1900/ffmpeg/` to the iPad and run `dpkg -i` on them together.
