# poppler 25.11.0 -> 26.12.0

Status: committed
Date: 2026-12-17  Commit: the series that adds this version of the file

Taken together with **glib 2.78.0 -> 2.90.2** and **cairo 1.16.0 -> 1.18.6**, which poppler now needs (your answer of 2026-12-16, option 2). All of it is installed on the iPad, and I found no regression. Committed the same day, after the review with the owner.

## Why
**poppler** ([NEWS](https://gitlab.freedesktop.org/poppler/poppler/-/blob/poppler-26.12.0/NEWS)); almost every release since 25.12 also fixes crashes on malformed documents:

| CVE | What | Severity |
|---|---|---|
| [CVE-2026-10118](https://security-tracker.debian.org/tracker/CVE-2026-10118) | out-of-bounds heap write from a crafted PDF, possible code execution | **high** |
| [CVE-2026-107705](https://security-tracker.debian.org/tracker/CVE-2026-107705) | stack overflow with a password over 127 bytes | availability impact high |
| CVE-2026-102621, -102620, -93312, -93313, -93314 | integer overflows, JBIG2 and TrueType bugs | low |

I found no recorded fix for CVE-2026-93311 and CVE-2026-93653, and didn't confirm which release has the one for -93313.

**glib** ([NEWS](https://gitlab.gnome.org/GNOME/glib/-/blob/2.90.2/NEWS)): CVE-2024-34397, CVE-2025-6052, -7039, -13601, -14087, -14512, CVE-2026-1484, -1485, -1489, -16118, and fixes without a CVE in GRegex, D-Bus authentication and Unix sockets.

**cairo** ([NEWS](https://gitlab.freedesktop.org/cairo/cairo/-/blob/1.18.6/NEWS)): overflow and malformed-input fixes; no CVE is named there.

Documented behaviour changes: cairo places text at sub-pixel positions, so letters are anti-aliased slightly differently. `g_get_num_processors()` counts only performance cores on Apple systems.

## What changed here
- **glib2.0 `2.90.2+ios1`**
  - Patch 0001 (sub-second file times) dropped, now upstream. Patch 0002 (iOS time zone) rebased.
  - New patch 0003: since 2.87.3 upstream gives GIO no module directory on iOS, which would have silently turned off TLS and dconf.
  - Built with meson 1.12.1. The private copy the night's run fetched is gone: the host's meson (`~/repos/meson`, branch `xios-1.12.1`) is now upstream 1.12.1 plus the one fork patch still needed (roadmap 82).
  - The host `gdbus-codegen` is now rebuilt when the glib version changes; before, it would have stayed at 2.78.
  - Gained: `gapplication`, `gio-querymodules`, man pages, and three new debs: `libgirepository-2.0-0`, `libgirepository-2.0-dev`, `girepository-tools`.
- **cairo `1.18.6+ios1`**: built with meson, because upstream removed autotools. Same backends, no exported function lost.
- **poppler `26.12.0+ios1`, poppler-qt6 `26.12.0+qt6ios1+ios1`**: `libpoppler154` is now `libpoppler167`. Compiled as C++23 with the private libc++ headers. Gained: PDFs with Brotli streams, and font subsetting when saving forms and annotations.
- **Rebuilt, because they link the core library:** kf6-filemetadata `6.30.0+ios4`, okular `26.08.1+ios4`. The new `libpoppler-qt6-3` has a `Breaks` on their older builds, which would load two poppler cores in one process.
- **Control only:** xios-kde `0.1.25` (built, not installed: it isn't on the iPad).
- **Nothing needed:** papers, zathura-pdf-poppler and the other users of glib and cairo. Library names are unchanged and no exported function is gone.

Nothing was lost. Not done:
- JPEG 2000 images in PDFs are still not drawn (openjpeg is off, as before).
- Colour management and TIFF output stay off: they need lcms 2.14 and libtiff 4.5, we have 2.12 and 4.2.
- New introspection data for glib 2.90 needs gobject-introspection 1.80 or newer; ours is 1.78, paired with gjs 1.78. The 2.78 data still works.
- glib's optional `libinotify-kqueue` file monitor: your recipe for that library isn't committed yet.

## Tests on the iPad
Same script and same files before and after, unless noted.

| Test | Result |
|---|---|
| 10 PDFs through pdfinfo, pdftotext, pdftoppm and pdftocairo (PNG, PDF, SVG) | same; the Brotli PDF, blank before, now shows its text |
| Rendered pages compared pixel by pixel | pdftoppm identical; pdftocairo differs only in text anti-aliasing (under 2% of pixels); the Brotli page aside |
| pdffonts, pdfdetach, pdfunite, pdfseparate | same |
| glib through gjs: dconf, time zone, file monitor, processes, sockets, D-Bus, file types | same |
| cairo and Pango drawing to PNG | identical image |
| KFileMetaData on the 10 PDFs | same, plus the Brotli text |
| KDE: Dolphin, Papers, Luciole thumbnails | same |
| GNOME: Shell, Files, Calculator | same |
| GNOME: Text Editor, Papers with a PDF open (after only) | work |
| niri, Noctalia, Firefox on an HTTPS page (after only) | work |
| Okular with two PDFs (after only, installed for the test and removed) | works |

- Luciole now writes "593 byte" instead of "593 bytes" in an Italian session: glib's updated translation, correct Italian.
- `gi-decompile-typelib` (new) crashes on some files. A stock Linux glib 2.90.2 does the same, so it's an upstream bug.
- **Not tested:** TLS through GIO (`glib-networking` isn't installed; dconf proves that modules load), font subsetting, zathura, XFCE, and an exploit for any CVE.
- **Not tested:** rebuilding other packages against the new glib and cairo. Old recipes may need fixes at their next rebuild, gobject-introspection 1.78 first of all.

On the iPad I also removed the unused `libpoppler154`, and changed the LAN repo source from this computer's Tailscale address, which didn't answer, to `192.168.1.22:8080`.

To go back:
```
apt-get install --allow-downgrades libglib2.0-0=2.78.0+ios4 libglib2.0-bin=2.78.0+ios4 libglib2.0-dev=2.78.0+ios4 libglib2.0-dev-bin=2.78.0+ios4 libcairo2=1.16.0-3+ios1 libcairo-gobject2=1.16.0-3+ios1 libcairo-script-interpreter2=1.16.0-3+ios1 libpoppler154=25.11.0+ios2 libpoppler-glib8=25.11.0+ios2 libpoppler-qt6-3=25.11.0+qt6ios1+ios1 poppler-utils=25.11.0+ios2 kf6-filemetadata=6.30.0+ios3
```

## For the owner
Settled in the review (owner, 2026-12-17):
1. Committed, one commit per package. `qt6-common.mk`'s `host-qttools` part went in first, because `kfilemetadata.mk` names it.
2. The unused glib patch 0001 is deleted.
3. glib and cairo are now watched for security fixes. The auditor couldn't see `glib2.0.mk` (it skipped variable names with a dot); fixed.
