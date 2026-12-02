# Pasteboard

Copy and paste between iOS apps and the Linux desktop. How Xios does it:
`x11/docs/clipboard-plan.md` and FIX_STRATEGIES 8.69. Source for the facts below:
the owner's iPad on iPadOS 16, while building the clipboard bridge (in the repo since
2026-11-13).

**Evidence:** none of these facts has a saved probe yet; except where noted they are
**Unverified** observations from building the clipboard bridge. Checks that would settle them:
a named-pasteboard test for asynchronous writes; the sandbox deny captured from the syslog into
a results file; a read-only `changeCount`/`hasStrings` tool run with and without
`paste-unchecked` (don't overwrite the owner's clipboard).

**Short version:** the sandboxed Xios app can write the pasteboard but can't read other
apps' copies; read from an unsandboxed tool with the pasteboard entitlements, and keep the
tool alive until the write has landed.

## A sandboxed app can't read other apps' copies

- **You see:** the Xios app shows "Allow Paste" for every copy made in another app, and
  nothing pastes even after Allow; `icli log syslog` shows
  `Xios(<pid>) deny(1) file-write-create .../tmp/CoordinatedZipFile*`.
- **Fact:** on iPadOS 16 UIKit stages another process's copy in the reader's container tmp,
  and the app's sandbox refuses that write, so the read returns nil. No sandbox exception
  entitlement lifted it, including one for the exact path.
- **In code:** the app only writes (`ClipboardLink`, `readsPasteboard = false`) and tags its
  items `com.max.xios.from-desktop`; reads happen in `xios-clipboard-bridge --ios`
  (`wayland/xios-pasteboard.m`), which skips tagged items.

## Unsandboxed tools need two entitlements

- **You see:** `pbpaste` prints `(null)` or triggers a prompt naming pids; `pbcopy` logs
  `pasteboard name com.apple.UIKit.pboard.general is not valid`.
- **Fact:** writing needs `com.apple.Pasteboard.background-access` (source: the comment in
  `x11/linux-build/build_info/pasteboard-utils-ent.xml`, from upstream PR #2); reading without a prompt
  needs `com.apple.Pasteboard.paste-unchecked`.
- **In code:** `xios-clipboard-bridge-ent.xml` has both.

## UIKit writes are asynchronous; reads need a run loop

- **You see:** a tool that writes and exits stores nothing; a long-running reader never sees
  `changeCount` change.
- **In code:** a writer reads `changeCount` before exiting
  (`ports/pasteboard-utils/patches/0001`); a reader spins its run loop
  (`CFRunLoopRunInMode(..., 0, true)`).
