# openssl 3.6.3 -> 3.6.5

Status: committed
Date: 2026-12-14  Commit: see `git log -- x11/docs/update-reports/openssl-3.6.5.md`

## Why
3.6.4 (25 Aug 2026) and 3.6.5 (29 Sep 2026) are security fix releases of the 3.6 series we ship.

**3.6.5 (most severe fix: High)**
- **CVE-2026-84782 (High):** DTLS retransmission of handshake messages uses a stale buffer offset. This can leak heap data or crash.
- Low severity:
  - CVE-2026-35189: heap growth in relative CRLDP processing.
  - CVE-2026-72897: out-of-bounds access after `SSL_set_SSL_CTX()` during a server handshake.
  - CVE-2026-75806: one datagram can tear down a DTLS 1.2 association.
  - CVE-2026-54872: timing side channel in generic EC scalar multiplication.
  - CVE-2026-54875 and CVE-2026-77696: timing side channels in SM2 (ARM64 is affected).
  - CVE-2026-75805: NULL dereference in the CMP client.
  - QUIC denial-of-service bugs: CVE-2026-35191, -42772, -54873, -75804, -84784.
- Fixes with no CVE: AES-SIV `EVP_DecryptFinal()` could report a stale success after an authentication failure; `OSSL_HTTP_get()` could be downgraded from HTTPS to HTTP by a redirect.

**3.6.4 (most severe fix: Moderate)**
- Moderate severity:
  - CVE-2026-63072: heap overflow in CMS AES-WRAP-PAD unwrapping.
  - CVE-2026-18798: QUIC double free.
  - CVE-2026-63076: invalid pointer dereference in the CMP server's PBM check.
- Low severity:
  - CVE-2026-75803: the AEAD tag isn't checked for empty ciphertext through `EVP_Cipher()` (ChaCha20-Poly1305, OCB), so a forgery is possible.
  - CVE-2026-14457: NULL dereference in RPK server signature-algorithm selection.
  - CVE-2026-54874: DTLS buffers too much memory for future-epoch records.
  - CVE-2026-54876: OCSP memory leak.
  - CVE-2026-63073 and CVE-2026-63074: CMP bugs.
  - CVE-2026-14456 and CVE-2026-63075: QUIC memory exhaustion.
- Fix with no CVE: CCM tags for empty ciphertexts weren't checked.

**Behaviour changes upstream documents:**
- TLS 1.3 clients cap `ticket_lifetime_hint` at 7 days (3.6.4).
- The FIPS provider requires an explicit fips-indicator (3.6.5). We don't build or ship the FIPS provider.
- An MSVC build flag change (3.6.5). It doesn't affect us.

**Sources:**
- https://raw.githubusercontent.com/openssl/openssl/openssl-3.6.5/CHANGES.md
- https://raw.githubusercontent.com/openssl/openssl/openssl-3.6.5/NEWS.md
- https://openssl-library.org/news/vulnerabilities/
- https://github.com/openssl/openssl/releases/tag/openssl-3.6.4
- https://github.com/openssl/openssl/releases/tag/openssl-3.6.5

Caveat: the CVE list came from a summarising web fetch of those pages, not from reading them line by line. The version and dates match the built library (`OpenSSL 3.6.5 29 Sep 2026`).

## What changed here
- **Recipe:** `recipes/openssl.mk` is at 3.6.5, with deb revision `3.6.5+ios1`. Nothing else in the recipe changed. It carries no port patches.
- **Tarball:** the recipe pins no checksum. I checked the downloaded tarball against upstream's `openssl-3.6.5.tar.gz.sha256` and it matches (`a2157c28...df98`).
- **New changelogs:** `build_info/libssl3.changelog` and `build_info/openssl.changelog`. These debs had none before.
- **Debs:** `libssl3`, `libssl-dev`, `libssl-doc` and `openssl`, all `3.6.5+ios1`. Their install names, dependencies and layout are the same as 3.6.3+ios2.
- **Build PATH:** the nightly runner's PATH lacks `~/cctools/bin`, `/usr/bin/vendor_perl` (po4a) and `/usr/bin/core_perl` (pod2man, which OpenSSL's `install_docs` needs). I added them for this build only; the openssh run hit the same problem. I did not edit the runner.
- **Sync gotcha:** `sync-procursus.py --only openssl` doesn't push `build_info/libssl3.changelog`, because it matches files by name. Use `--only openssl,libssl3`.

## Tests on the iPad
The iPad was on 192.168.1.8 and later on Tailscale (100.94.183.71). The same script ran before the update (3.6.3+ios2 installed) and after (3.6.5+ios1). The `openssl` CLI isn't installed on the iPad, so I ran the CLI binary from each version's deb out of a temporary directory.

- **openssl CLI:**
  - `version`.
  - `s_client` with verification to example.com (TLS 1.3), www.google.com (TLS 1.3, ALPN h2) and github.com (TLS 1.2).
  - `speed` for AES-128-GCM, SHA-256 and X25519. The results are the same within noise.
  - An enc round trip and SHA-256/SHA3 digests.
  - ed25519 signing and verifying.
  - RSA self-signed certificate creation and verification.
  - ML-KEM and ML-DSA are present.
- **Programs that use the library:**
  - curl: HTTPS, HTTP/2, github.com.
  - curl rejecting bad certificates on badssl.com.
  - git `ls-remote` over HTTPS.
  - python3.14 `ssl` with an HTTPS fetch.
  - ssh-keygen: ed25519, ecdsa and rsa keys; `-Y sign`/`verify`.
  - `ssh -V`, `sshd -t`, sudo.
- **sshd, before installing:**
  - With the new libs loaded through `DYLD_LIBRARY_PATH`, `ssh -V` reported 3.6.5 and `sshd -t` passed.
  - A second sshd on port 2223 accepted a key login.
  - While installing, two fallbacks were kept: an sshd on 2224 running the old libs, and an open port-22 connection.
- **sshd, after installing:**
  - New connections on port 22 (root and mobile) and on 2222 worked.
  - The old connection survived.
- **Result:** everything matched the baseline except the version strings. No regression.
  - badssl.com reset connections at random from this network, for both versions. Where a connection got through, the two versions rejected bad certificates the same way:
    - wrong host and untrusted root, compared side by side;
    - self-signed and expired, rejected by 3.6.5.
  - The first ssh-keygen re-run failed only because the baseline run had left its files behind. A clean re-run passed.
- **Not tested:**
  - DTLS, QUIC, CMS and CMP, which most of the CVEs concern. Nothing installed uses them in a way I could exercise.
  - The desktop programs that link libssl3 (`mixxx`, `kf6-archive`), cargo, libgit2, ldid.
  - apt over HTTPS: the LAN repo is plain HTTP.
- **Cleanup:**
  - The test files and both test sshds were removed from the iPad.
  - Rollback debs (3.6.3+ios2) are in `~/.cache/xios-nightly/2026-12-14/openssl/rollback/` and still in `build_dist`.

## For the owner
1. **The recipe doesn't match its own note.** The rule in `upstream-version-policy.json` says this TLS stack is vendored as `ladybird-tls` and must not shadow base openssl. But the recipe builds the base package names: `libssl3`, `libssl-dev` and `openssl` in `/var/jb/usr/lib`. 3.6.3+ios2 has been installed that way since 2026-11-05, replacing Procursus's 3.2.1, and sshd, apt, curl and git work with it. This update kept that shape and didn't change the packaging. If the vendored layout is still what you want, that is a separate change; otherwise the note (and the recipe's header comment) should be updated.
2. **A dead check in the recipe.** Its stale-tree guard checks for "3.5.3" in `VERSION.dat`, so it wipes the tree on every setup. That is harmless now (`rebuild-` wipes anyway), but the check does nothing useful. I left it alone.
3. **apt warning from BigBoss.** `apt-get update` on the iPad reports the BigBoss source as unsigned (`NO_PUBKEY 694D17D38764B4F4`). This has nothing to do with openssl, but apt prints an error on every update.
