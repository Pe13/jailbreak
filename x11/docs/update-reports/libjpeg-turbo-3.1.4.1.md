# libjpeg-turbo 3.1.1 -> 3.1.4.1

Status: committed
Date: 2026-12-16  Commit: 6e7772a

## Why
Fix releases 3.1.2, 3.1.3, 3.1.4 and 3.1.4.1 of the 3.1 series
(https://github.com/libjpeg-turbo/libjpeg-turbo/releases). Upstream gives no CVE ids or severity ratings.
- 3.1.4: `tjDecompress2()` with scaling on a lossless JPEG left the image unscaled, which could overrun a
  caller's buffer that was sized for the scaled image. Also a division by zero in `jpegtran -drop` with a
  crafted drop image, a memory leak and possible caller double free in `tj3Compress*()`/`tj3Transform()`
  with a pre-allocated destination buffer, and libjpeg/TurboJPEG hardening.
- 3.1.2: use of freed memory in `jpeg_skip_scanlines()` when an instance is reused (found only with ASan).
- 3.1.3: TurboJPEG API hardening (zero-sized reused destination buffer, `TJPARAM_LOSSLESS`/`COLORSPACE` misuse).
- 3.1.4.1: CMake package config files made relocatable (we ship none).
- Documented behaviour changes (not regressions): `tj3Transform()` ignores an ICC profile set with
  `tj3SetICCProfile()` when `TJPARAM_SAVEMARKERS` is 2 or 4 and `TJXOPT_COPYNONE` is not set;
  `tj3EncodeYUV*8()` and `tj3CompressFromYUV*8()` ignore `TJPARAM_LOSSLESS` and `TJPARAM_COLORSPACE`.

## What changed here
- `x11/linux-build/recipes/libjpeg-turbo.mk`: version 3.1.4.1, debs `3.1.4.1+ios1`. No patches, no pinned checksum.
- New changelogs: `libjpeg62-turbo`, `libturbojpeg0`, `libjpeg-turbo-progs` (none existed before).
- Debs built: `libjpeg62-turbo`, `libjpeg62-turbo-dev`, `libjpeg-turbo-progs`, `libturbojpeg0`,
  `libturbojpeg0-dev`, all `3.1.4.1+ios1`. The file lists are identical to 3.1.1 apart from the changelogs;
  the configure options are unchanged, so no feature is lost.
- Dependents (libpoppler154, libtiff5, libgdk-pixbuf-2.0-0, libgtk-4-1, qt6-base, grim, swayimg, libgd3,
  libsixel1, libffmpegthumbnailer5, ...): **none rebuilt.** Install names (`@rpath/libjpeg.8.dylib` 8.3.2,
  `@rpath/libturbojpeg.0.dylib` 0.4.0), compatibility versions and the exported symbols of both
  libraries are identical to 3.1.1 (`nm -gU` diff empty); no control pins the version. No dependent waits.

## Tests on the iPad
The iPad was reachable (100.94.183.71). No desktop session was running, so I could not test a browser or a
`grim` screenshot. Before (3.1.1) and after (3.1.4.1):
- Test program (decode a 4:2:0 baseline and a 4:4:4 progressive JPEG, re-encode with libjpeg and with
  TurboJPEG): decoded pixel hashes and encoded bytes identical before and after, for a program built
  against 3.1.1 and for one built against 3.1.4.1.
- `pdftoppm` (poppler, links libjpeg) on a PDF with an embedded JPEG, output as PNG, PPM and JPEG:
  md5 of all three identical before and after.
- `grim -h` and `swayimg --version` start with the new library (dyld resolves it).
- Not tested: the 3.1.4 bug fixes themselves, Qt/GTK image loading, `libjpeg-turbo-progs`
  (not installed on the iPad; the files are the same list as before), `libturbojpeg0` (not installed either;
  I ran the new `libturbojpeg.0.dylib` from the test directory).
- Installed on the iPad: `libjpeg62-turbo` and `libjpeg62-turbo-dev` 3.1.4.1+ios1 (the two that were there).
  Test files removed from the iPad; the old debs stay in `build_dist` for rollback.

## For the owner
Nothing.
