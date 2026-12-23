# firefox 162.0.1 -> 162.0.2

Status: committed
Date: 2026-12-23  Commit: the one that adds this report ("firefox 162.0.2+ios1")

## Why
A bug fix release of 2026-12-21, with no security advisory found: right-to-left text shown reversed, tabs
crashing on some SVG text effects, blank pages after a link, a crash when deleting a lot of history.
The nightly run of 2026-12-22 prepared it, but its build was terminated after 44 minutes and it wrote no
report. The recipe already said 162.0.2, so the next night took it as done.

## What changed here
- `recipes/firefox.mk`: version 162.0.2, deb `162.0.2+ios1`. All patches apply.
- Same file list, linked libraries, rpaths, entitlements and dependencies as 162.0.1+ios4.

## Tests on the iPad
In a KDE desktop in the background, as `mobile`, with a fresh profile, on angle `+xios3`:
- Hebrew and Arabic text, blurred SVG text, SHA-256, wasm: correct.
- WebGL 1 and 2: 160 canvases, no wrong `readPixels`.
- Wikipedia over HTTPS: drawn correctly. No new crash reports.

Not tested: video, audio, typing, the crashes upstream fixed.

## For the owner
WebRTC (video calls) is not in our Firefox, in this version or in 162.0.1: see `docs/handoff/firefox.md`.
To go back: `apt-get install --allow-downgrades firefox=162.0.1+ios4`.
