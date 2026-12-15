// Defaults for Firefox on iOS (Xios desktops). Change them in about:config.

// AV1 is decoded on the CPU (the M1 has no AV1 decoder) and plays YouTube at 1080p60 with
// 4-26% of frames dropped at about 120% of a core; without it YouTube serves VP9, which played
// with 0-4% dropped at about 75% (2026-12-01, firefox.md). Video only offered in AV1 won't play.
pref("media.av1.enabled", false);
