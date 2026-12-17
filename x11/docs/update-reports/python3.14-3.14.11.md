# python3.14 3.14.10 -> 3.14.11

Status: committed
Date: 2026-12-17  Commit: the one that adds this file

## Why
A security release (2026-12-08). Changelog: https://docs.python.org/release/3.14.11/whatsnew/changelog.html

Fixes that apply to us:
- bundled expat 2.11.0: CVE-2026-113351, -115506, -117610, -118370, -124317, -128241, -134703
- `http.cookies` (CVE-2026-16052), `http.cookiejar` (-124249), `imaplib` STARTTLS (-115559),
  `socket.getaddrinfo` null bytes (-116566), gzip/tarfile/zipfile command lines (-115791)
- proxy credentials sent to a direct server, asyncio TLS memory growth, a `bytearray` overflow

Behaviour changes upstream documents:
- `http.cookies` rejects `;` in attribute values; `getaddrinfo` rejects null bytes.
- `http.client` checks `Content-Length` and chunk sizes strictly.
- The gzip, tarfile and zipfile commands no longer remove `sys.path[0]`.
- `datetime`, `zipfile`, `lzma`/`bz2` and `xml.dom.minidom` reject some malformed input they accepted before.
- The pip bundled for venvs is 26.3 (was 26.2.2).

## What changed here
- Recipe bumped. Debs: `python3.14`, `libpython3.14`, `libpython3.14-dev` and `python3`,
  all `3.14.11+ios1`, with changelog entries for `python3.14` and `python3`.
- The port patches stay. The iOS pip patch applied to pip 26.3 with an offset (fuzz 2);
  I checked that the changed code is in the right function.
- No newer dependency was needed.
- Dependents: `liblldb-21` needs no rebuild. The library's install name and exported symbols
  are identical to 3.14.10, and its `lldb` scripting works with the new one.
- No files or modules lost. `_tkinter` is the one optional module not built.

## Tests on the iPad
The same tests ran on 3.14.10+ios5 and then on 3.14.11+ios1:
- `python3`, `python`, `python3.14`, the main extension modules, HTTPS, asyncio TLS,
  multiprocessing: pass both times.
- A venv: pip installed `charset-normalizer`, and built `markupsafe` with its iOS extension
  from source. Pass both times.
- `lldb` running a Python script: pass, now reports 3.14.11.
- Python's own tests (the parts covering what changed): 6 of 62 entries fail both times,
  with the **same 27 failing or erroring tests** and nothing new. One entry, `test_expat`,
  is a name I passed that doesn't exist. `test_subprocess` aborts in `test_no_leaking` both
  times, so the rest of that file did not run. The other failures are in `test_asyncio`
  (subprocess tests), `test_site` and `test_sysconfig`.
- Cookie and null-byte fixes checked directly: both inputs are now rejected.

The iPad went into standby during the second run, which froze the tests until it was rerun
with a connection keeping it awake. The home address 192.168.1.8 was used; the Tailscale
one in `device.env` stopped answering partway through the night.

## For the owner
- **zstd:** this release also moves Python's iOS build script to zstd 1.6.0 for
  CVE-2026-124851 (crafted compressed data can leak decompressor memory). Our Python uses the
  system `libzstd1`, which is **1.5.5+ios1**, inside the affected range (1.5.1 to 1.5.7).
  I found no `zstd` rule in `upstream-version-policy.json`, so the nightly run would not pick
  it up. I did not change it: it is worth adding a rule or a task.
  (https://security-tracker.debian.org/tracker/CVE-2026-124851,
  https://openwall.com/lists/oss-security/2026/11/24/1)
  **Answered (owner, 2026-12-17):** yes, zstd is now watched and the nightly run takes 1.6.0.
