# gnutls 3.8.13 -> 3.8.14

Status: committed
Date: 2026-12-16  Commit: see git log (gnutls 3.8.14)

## Why
Release notes: https://gitlab.com/gnutls/gnutls/-/blob/3.8.14/NEWS (released 2026-11-18).
- Security advisories, all rated low by upstream: CVE-2026-127039 (crash on cert list allocation failure), CVE-2026-127040 (RSA-PSK username copy failure), CVE-2026-127231 (double free in name-constraints cleanup).
- Unrated fixes: buffer overrun in deterministic DSA signing with an oversized q, leaks in cert printing, stale params in the PKCS#11 AEAD/MAC wrappers, uninitialised CRL reasons, cross-family IP name constraints, URI/UPN/directoryName constraints now enforced.
- Documented behaviour change (not a regression): chains whose intermediate CAs carry name constraints of types GnuTLS cannot match (URI, directoryName, other SAN types) are now rejected with GNUTLS_CERT_SIGNER_CONSTRAINTS_FAILURE.
- New API: HPKE and ML-DSA raw public key functions. New configure option `--enable-tls11-support` (default on). Removed upstream: bundled libtasn1 and `--with-nettle-mini` (we already link the system libtasn1, nettle and GMP).

## What changed here
- `x11/linux-build/recipes/gnutls.mk`: version 3.8.14, deb `3.8.14+ios1`, comment updated. No patches (the recipe only has sed fixes, which still apply). The recipe pins no checksum; tarball sha256 (host download): 7e2d258071f5db9620aa7ff34259331d004f7beafa3eb18560cfaf60acfbf02a.
- `x11/linux-build/build_info/libgnutls30.changelog`: new (the deb had none).
- Debs in `build_dist/iphoneos-arm64-rootless/1900/gnutls/`: gnutls-bin, libgnutls30, libgnutlsxx30, libgnutls30-dev, all `3.8.14+ios1`. The `3.8.13+ios2` debs are still there for rollback.
- Soname `libgnutls.30` unchanged; compat version 73 -> 74 (new functions only). Public exports are a strict superset of 3.8.13's (only internal `_gnutls_*` helpers were renamed). The file lists of all four debs are identical to before. Configure summary: PKCS#11, OCSP, PSK, DTLS-SRTP, TLS 1.0/1.1 on; TPM, SRP, HPKE off (HPKE is a new opt-in feature upstream; not enabled).
- Dependents: apt (https method, links libgnutls), glib-networking, libvte, tigervnc link it by soname only, so none needed a rebuild, a bump or a Breaks line. No dependent was changed.

## Tests on the iPad
Same script before (3.8.13+ios2) and after (3.8.14+ios1); outputs identical apart from versions and session IDs:
- `gnutls-cli` TLS 1.3 handshakes with google.com, cloudflare.com, github.com: certificate trusted, same cipher suites.
- TLS 1.2-only handshake (google.com): same.
- expired.badssl.com: "chain uses expired certificate"; wrong.host.badssl.com: "name does not match". Same.
- `certtool`: key generation, self-signed ECDSA certificate, print, verify-self: same.
- Local `gnutls-serv --echo` plus `gnutls-cli` over loopback with an RSA certificate: handshake and echo OK.
- apt https method (`apt-helper download-file https://apt.procurs.us/...`): 7428 bytes both times (the baseline run of this step had a wrong path; the pre-update fetch was done by hand with the same result).
Installed through the LAN repo; `gnutls-bin` removed again afterwards (installed only for testing); `libgnutls30` stays at 3.8.14+ios1. Test files deleted.

Not tested: libvte, glib-networking and tigervnc (not installed or no desktop session running), DTLS, the new name-constraint rejections, and the C++ library libgnutlsxx.

## For the owner
Nothing. Only my two files were committed; the worktree's other changes were left alone.
