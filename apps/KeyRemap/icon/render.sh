#!/bin/sh
# Render icon.svg to the AppIcon PNGs that Resources/Info.plist names. Needs rsvg-convert.
set -e
cd "$(dirname "$0")"
R=../Resources
for base in 29 40 50 57 60 72 76; do
  for scale in 1 2 3; do
    case "$base:$scale" in 50:3|72:3|76:3) continue ;; esac
    px=$((base * scale))
    suffix=""; [ "$scale" -gt 1 ] && suffix="@${scale}x"
    rsvg-convert -w "$px" -h "$px" icon.svg -o "$R/AppIcon${base}x${base}${suffix}.png"
  done
done
