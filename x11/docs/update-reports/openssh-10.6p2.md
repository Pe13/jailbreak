# openssh 9.7p1 -> 10.6p2

Status: committed
Date: 2026-12-14  Commit: see `git log -- x11/docs/update-reports/openssh-10.6p2.md`

## Why
9.7p1 is affected by **CVE-2024-6387** ("regreSSHion", a signal-handler race in sshd that can give
remote code execution as root; fixed in 9.8). Other security fixes in 9.8 to 10.6p2:
CVE-2024-39894 (ObscureKeystrokeTiming did nothing, 9.8), CVE-2025-26465 (MITM with
VerifyHostKeyDNS) and CVE-2025-26466 (SSH2_MSG_PING memory/CPU DoS), both 9.9p2; DisableForwarding
not disabling X11/agent forwarding (10.0); control characters in command-line usernames (10.1);
scp `-O` keeping setuid bits, ECDSA PubkeyAcceptedAlgorithms bypass, principals matching (10.3);
sftp/scp download-location bugs, client use-after-free on host-key change, missing auth delay
(10.4); ssh-agent lock bypass via session-bind, mux use-after-free, `restrict` not covering tunnels
(10.5); compression side channel, sftp path validation, GSSAPI credential handling (10.6); a
password-auth bypass on musl without PAM (10.6p2; does not apply to us).
Notes: https://www.openssh.org/releasenotes.html (sections 9.8p1 to 10.6p2).

Behaviour changes upstream documents (not regressions):
- sshd is split into `sshd`, `sshd-session` (9.8) and `sshd-auth` (10.0). Privilege separation
  can no longer be turned off (9.8); `UsePrivilegeSeparation` is now a deprecated, ignored option.
- DSA removed (10.0). Default key exchange is now `mlkem768x25519-sha256` (post-quantum); finite
  field DH is off in sshd by default (10.0). ssh warns on non-PQ key exchange (10.1).
- ssh-agent sockets move from `/tmp` to `~/.ssh/agent` (10.1). sshd blocks addresses that keep
  failing auth (PerSourcePenalties, 9.8). `sshd -G` prints mixed-case names (10.4). scp `-R`
  warns it is deprecated (10.6). Compression less effective (10.6).
- 10.6 adds a default `ssh_host_mldsa44_ed25519_key` host key; it doesn't exist on the iPad, so
  sshd skips it.

## What changed here
- `recipes/openssh.mk`: version 10.6p2, deb `10.6p2-1+ios1`.
- Procursus's `build_patch/openssh/ios.diff` is **no longer applied**: it put back the
  "UsePrivilegeSeparation no" mode upstream deleted, and its servconf.c hunks target code that
  no longer exists. Its sshd_config change (`PermitRootLogin yes`) is now a checked `sed` in the
  recipe. The file is still in the Procursus tree; it just isn't called.
- Privilege separation now really runs: `--with-privsep-user=_sshd` (iOS's own uid 75) and
  chroot `/var/jb/var/empty`.
- `--with-sandbox=no`: configure picked the macOS "darwin" sandbox, but iOS has no named
  profiles. On the iPad, `sshd-auth` died with `sandbox_init: pure-computation: profile not found`
  and every login failed. Upstream also builds with no sandbox on macOS SDK >= 27.
- `ac_cv_have_decl_{le32toh,le64toh,htole64,htobe32}=no`: clang 23's own `<endian.h>` made
  configure think these are declared, but the recipe has always dropped `HAVE_ENDIAN_H`, so the
  new libcrux (ML-KEM) code failed with "undeclared function 'htobe32'".
- `openssh-server` now ships `libexec/sshd-session` and `libexec/sshd-auth`. Without them sshd
  can't accept a connection.
- `sshd-keygen-wrapper` no longer tries `ssh-keygen -t dsa`. That would fail on every connection.
- New changelogs: `build_info/openssh-{client,server,sftp-server}.changelog`.
- Debs: `openssh-client`, `openssh-server`, `openssh-sftp-server` `10.6p2-1+ios1`. The `openssh`
  metapackage stays `1:0`.

## Tests on the iPad
iPad over Tailscale (100.94.183.71). The tests ran on 9.7p1 before the update and on 10.6p2 after.
- **Server:** the host connected to the iPad's sshd and ran these tests.
  - Banner and key exchange.
  - Key login as root and as mobile.
  - A pty.
  - A 3 MB sftp put/get round trip.
  - scp round trips (default mode and legacy `-O`).
  - `-L` and `-R` forwarding (`-R` fetched the LAN repo index through the tunnel: HTTP 200).
  - Host key fingerprint (unchanged).
- **Client on the iPad:** the iPad's tools ran against a temporary key-only sshd on the host.
  - `ssh -V`.
  - `ssh-keygen`: ed25519/rsa/ecdsa key generation, `-Y sign`/`verify`.
  - ssh exec.
  - sftp and scp round trips.
  - ssh-agent with `ssh-add` and agent auth.
  - `git ls-remote` over ssh.
- **Before installing:** the new `sshd -t` passed against the iPad's real config. A second new
  sshd on port **2223** (2222 is already a launchd listener here) passed the whole server suite.
  `ps` showed `sshd-auth` running as `_sshd`.
- **Install:** done while the 2223 sshd and an open port-22 connection were kept as fallbacks.
  The old connection survived. A new connection on port 22 and one on 2222 both worked.
  `sshd-auth` runs as `_sshd` under launchd too.
- **Result:** every test passed, before and after. The only differences are documented ones: the
  version string, the ML-KEM key exchange and the agent socket directory.
- One baseline run of the `-L` check printed nothing because of a stale control socket in my test
  harness. An earlier 9.7p1 run passed it.
- **Cleanup:** test files and test sshds were removed. Rollback debs (9.7p1) are in
  `~/.cache/xios-nightly/2026-12-14/openssh-scripts/rollback/` and in `build_dist`.
- **Not tested:**
  - Password and keyboard-interactive (PAM) login, since I only have keys.
  - X11 forwarding.
  - The `u.blanxd.sshswitch` / `opensshport` tweaks' UI. Their dpkg trigger ran and restored the
    custom settings.

## For the owner
1. **The pre-auth process has no OS sandbox** (`--with-sandbox=no`). It runs as `_sshd` in an
   empty chroot, which is already far tighter than 9.7p1 here: privsep was off and pre-auth ran
   as root. An `rlimit` sandbox (no new files or processes) is possible. It needs a check on the
   iPad that `select()` works with `RLIMIT_NOFILE` 0, plus a configure override, because configure
   refuses `rlimit` when cross-compiling. Do you want that as follow-up work?
2. **The nightly runner's PATH is missing tools.** `run-nightly.sh` sets
   `PATH=~/.local/bin:/usr/local/bin:/usr/bin:/bin`, which lacks `~/cctools/bin` (the cross
   compiler) and `/usr/bin/vendor_perl` (po4a). Every Procursus build then fails at once
   ("Install po4a", then "C compiler cannot create executables"). I added both to PATH for this
   build only and did not edit the runner.
3. **`apt-get update` fails on the iPad.** Five third-party sources are unsigned or missing keys:
   siieo.github.io, creaturecoding.com, ellekit.space, apt.owngoal.dev and thebigboss. I updated
   only the LAN source
   (`-o Dir::Etc::sourcelist=sources.list.d/lan-repo.sources -o Dir::Etc::sourceparts=-`).
4. **Optional: PQ host key.** sshd 10.6 would also offer an ML-DSA host key if
   `ssh_host_mldsa44_ed25519_key` existed. The keygen wrapper doesn't create it. Adding it changes
   what clients see on first connect, so I left it.
