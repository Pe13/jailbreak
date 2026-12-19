#!/usr/bin/env bash
# niri session (ROADMAP R29, docs/handoff/niri-noctalia.md). Started by root through
# xios-session's `niri` preset; iosc stays root and owns the output, the rest runs as mobile:
#   iosc (wayland-0) -> niri nested as a Wayland client (its own wayland-N) -> noctalia
# plus a session D-Bus, PipeWire + WirePlumber (module-xios to xios-audiod / xios-mediad)
# and pipewire-pulse on the session's own socket ($XDG_RUNTIME_DIR/pulse/native), with
# xios-sysintd's PULSE_SERVER pointed at it so the iPad volume buttons reach the PipeWire
# sink. KDE and GNOME keep using the shared PulseAudio; nothing here touches it.
#
# Run as root with the environment xios-session sets (see xios_session_niri), or by hand for
# diagnosis. `run-niri-session.sh --inner` is the mobile part, run inside dbus-run-session.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
SCRIPT="$SCRIPT_DIR/${BASH_SOURCE[0]##*/}"
XS_JB="${XS_JB-/var/jb}"
XS_PREFIX="${XS_PREFIX:-$XS_JB/usr}"
XS_TMP="${XS_TMP:-$XS_JB/tmp}"
LIBEXEC="${LIBEXEC:-$XS_JB/libexec/xios-session}"
NIRI_USER_HOME="${NIRI_USER_HOME:-$XS_JB/var/mobile}"
export PATH="$XS_PREFIX/local/bin:$XS_PREFIX/bin:$XS_PREFIX/sbin:$XS_JB/bin:$XS_JB/sbin:/usr/bin:/bin:$PATH"

NIRI_LOG="${NIRI_LOG:-$XS_TMP/niri-session.log}"

# ---------------------------------------------------------------------------
# mobile part: everything after iosc, inside the session bus
# ---------------------------------------------------------------------------
if [ "${1:-}" = --inner ]; then
  RT="$XDG_RUNTIME_DIR"
  # iOS's soft open-files limit is 256 (ios-wiki/platform-basics.md). Noctalia watches every
  # directory of its icon theme, and on Darwin each inotify watch is an open fd
  # (libinotify-kqueue): with Breeze (about 500 directories with hicolor) it ran out and
  # lost D-Bus and its IPC. The KDE session raises it the same way (run-kde-plasma.sh).
  XIOS_NIRI_NOFILE="${XIOS_NIRI_NOFILE:-4096}"
  ulimit -Sn "$XIOS_NIRI_NOFILE" 2>/dev/null ||
    echo "!! could not raise nofile soft limit to $XIOS_NIRI_NOFILE; continuing with $(ulimit -Sn 2>/dev/null || echo unknown)"
  printf '%s\n' "$DBUS_SESSION_BUS_ADDRESS" >"$RT/niri-session-bus"
  export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"

  start_bg() {  # start_bg <name> <cmd...>: log in $RT/<name>.log, pid in $RT/<name>.pid
    local name="$1"; shift
    "$@" >"$RT/$name.log" 2>&1 </dev/null &
    printf '%s\n' "$!" >"$RT/$name.pid"
  }

  # Session helpers, one per session bus. sysintd's pactl talks to pipewire-pulse (the
  # socket below). They start before PipeWire so module-xios can ask sysintd for the
  # iPad volume when it loads.
  mkdir -p "$RT/pulse"
  export PULSE_SERVER="unix:$RT/pulse/native"
  export XIOS_HWBRIDGE_BUS=session
  # xios-nm-bridge: the iPad Wi-Fi as NetworkManager, for Noctalia's network panel.
  for h in xios-hwbridged xios-sensord xios-sysintd; do
    [ -x "$XS_PREFIX/libexec/$h" ] && start_bg "$h" "$XS_PREFIX/libexec/$h"
  done
  # xios-respawn restarts the bridge if it crashes (it once died on a failed scan).
  if [ -x "$XS_PREFIX/libexec/xios-nm-bridge" ]; then
    if [ -x "$XS_PREFIX/libexec/xios-respawn" ]; then
      start_bg xios-nm-bridge "$XS_PREFIX/libexec/xios-respawn" "$XS_PREFIX/libexec/xios-nm-bridge"
    else
      start_bg xios-nm-bridge "$XS_PREFIX/libexec/xios-nm-bridge"
    fi
  fi
  for _ in $(seq 1 20); do [ -S "${XIOS_SYSINT_SOCK:-$XS_TMP/xios-sysint.sock}" ] && break; sleep 0.1; done

  # Audio: PipeWire is this session's only sound server. module-xios takes the slot's
  # sysintd from XIOS_SYSINT_SOCK (exported by xios-session).
  start_bg pipewire pipewire
  for _ in $(seq 1 50); do [ -S "$RT/pipewire-0" ] && break; sleep 0.1; done
  start_bg wireplumber wireplumber
  PULSE_RUNTIME_PATH="$RT/pulse" start_bg pipewire-pulse pipewire-pulse
  for _ in $(seq 1 50); do [ -S "$RT/pulse/native" ] && break; sleep 0.1; done

  # niri nested in iosc. It names its own socket (first free wayland-N in $RT) and its
  # IPC socket niri.<wayland>.<pid>.sock, read below.
  export XDG_CURRENT_DESKTOP=niri XDG_SESSION_TYPE=wayland
  # Keyboard layout: iosc turns each key from the app into an evdev code through its
  # keymap, built from <home>/.config/xios/keyboard (iosc_input.c; default "it"), and
  # niri reads those codes through its own keymap. With an empty `xkb {}` in its config
  # niri asks org.freedesktop.locale1, which iOS doesn't have, and compiles with
  # libxkbcommon's defaults: XKB_DEFAULT_LAYOUT/VARIANT, else "us", so an Italian
  # keyboard typed as US. Give niri the same layout iosc uses, as KDE (kxkbrc) and
  # GNOME (meta-backend-ios.c) get it; an `xkb { layout ...; }` in the niri config
  # still wins. Read at start: a changed setting applies to the next niri session.
  XIOS_KB_LAYOUT=it XIOS_KB_VARIANT=
  if [ -r "$HOME/.config/xios/keyboard" ]; then
    XIOS_KB_LAYOUT="$(sed -n 's/^layout=//p' "$HOME/.config/xios/keyboard" | head -1)"
    XIOS_KB_VARIANT="$(sed -n 's/^variant=//p' "$HOME/.config/xios/keyboard" | head -1)"
    [ -n "$XIOS_KB_LAYOUT" ] || XIOS_KB_LAYOUT=it
  fi
  echo "keyboard layout: $XIOS_KB_LAYOUT${XIOS_KB_VARIANT:+ ($XIOS_KB_VARIANT)}"
  XKB_DEFAULT_LAYOUT="$XIOS_KB_LAYOUT" XKB_DEFAULT_VARIANT="$XIOS_KB_VARIANT" start_bg niri niri
  NIRI_PID="$(cat "$RT/niri.pid")"
  NIRI_SOCKET="" NIRI_WAYLAND=""
  for _ in $(seq 1 100); do
    for s in "$RT"/niri.wayland-*."$NIRI_PID".sock; do
      [ -S "$s" ] && NIRI_SOCKET="$s"
    done
    [ -n "$NIRI_SOCKET" ] && break
    kill -0 "$NIRI_PID" 2>/dev/null || break
    sleep 0.1
  done
  if [ -z "$NIRI_SOCKET" ]; then
    echo "niri exited or made no IPC socket; see $RT/niri.log"
    exit 1
  fi
  NIRI_WAYLAND="${NIRI_SOCKET##*/niri.}"; NIRI_WAYLAND="${NIRI_WAYLAND%.$NIRI_PID.sock}"
  printf '%s\n' "$NIRI_WAYLAND" >"$RT/niri-wayland-display"
  echo "niri up: WAYLAND_DISPLAY=$NIRI_WAYLAND NIRI_SOCKET=$NIRI_SOCKET"

  # Clipboard. The Xios app's clipboard link reaches iosc only, and niri nested as a
  # Wayland client keeps its own selection, so copies never crossed between iOS and niri
  # apps. The bridge (iosc package, the one KDE runs between iosc and KWin) mirrors the
  # selection between iosc (wlr data-control) and niri (ext data-control), and with --ios
  # also reads iOS copies, which the sandboxed app cannot. It exits when either goes away.
  CLIPBOARD_BRIDGE_BIN="${CLIPBOARD_BRIDGE_BIN:-$XS_PREFIX/local/bin/xios-clipboard-bridge}"
  if [ -x "$CLIPBOARD_BRIDGE_BIN" ]; then
    start_bg clipboard-bridge "$CLIPBOARD_BRIDGE_BIN" --ios "$WAYLAND_DISPLAY" "$NIRI_WAYLAND"
    echo "clipboard bridge: iOS + $WAYLAND_DISPLAY <-> $NIRI_WAYLAND (pid $(cat "$RT/clipboard-bridge.pid"))"
  else
    echo "clipboard bridge: none at $CLIPBOARD_BRIDGE_BIN; no clipboard between iOS and niri apps"
  fi

  # The shell, on niri's socket. Its icons follow KDE's icon theme (kdeglobals [Icons] Theme,
  # breeze-dark on the iPad) rather than GSettings', which is GNOME's and unset here, so
  # "Adwaita": that has no colour icons for KDE apps (Konsole, System Settings fell back to a
  # generic icon). NOCTALIA_ICON_THEME is Noctalia patch 0010; GSettings stays GNOME's.
  ICON_THEME=""
  for f in "$HOME/Library/Preferences/kdeglobals" "$XDG_CONFIG_HOME/kdeglobals"; do
    [ -r "$f" ] || continue
    ICON_THEME="$(awk -F= '/^\[/{s=($0=="[Icons]")} s&&$1=="Theme"{print $2; exit}' "$f")"
    [ -n "$ICON_THEME" ] && break
  done
  [ -n "$ICON_THEME" ] || ICON_THEME=breeze
  NOCTALIA_ICON_THEME="$ICON_THEME" WAYLAND_DISPLAY="$NIRI_WAYLAND" NIRI_SOCKET="$NIRI_SOCKET" start_bg noctalia noctalia
  echo "noctalia icon theme: $ICON_THEME"
  echo "noctalia started (pid $(cat "$RT/noctalia.pid"))"

  # Stay in the bus until niri ends. niri is this shell's child, so wait gives its status.
  # A stop of the desktop kills this process group, this shell with it, so reaching the
  # end normally means niri itself quit: niri's quit action (Mod+Shift+E) or Noctalia's logout,
  # shutdown or reboot, which all quit niri (/var/jb/etc/xdg/noctalia/50-xios.toml).
  # That ends the whole desktop the way KDE's logout does: xios-session stops this slot
  # through ioscd, the root daemon the Xios app uses (a mobile process cannot clear the
  # slot's root-owned files); directly only if ioscd is down.
  # A niri that crashed ends the desktop too (it would otherwise stay "up" as a bare iosc);
  # its log is kept first, since the stop removes the runtime dir. Exit statuses of a
  # SIGHUP, SIGINT, SIGKILL or SIGTERM mean a stop from outside is already under way.
  wait "$NIRI_PID"
  rc=$?
  echo "niri exited ($rc)"
  for n in clipboard-bridge noctalia pipewire-pulse wireplumber pipewire xios-nm-bridge xios-sysintd xios-sensord xios-hwbridged; do
    p="$(cat "$RT/$n.pid" 2>/dev/null)"; [ -n "$p" ] && kill "$p" 2>/dev/null
  done
  case "$rc" in
    129|130|137|143) exit 0 ;;
    0) ;;
    *) cp -f "$RT/niri.log" "$XS_TMP/niri-exit${XIOS_SESSION_SLOT:+-$XIOS_SESSION_SLOT}.log" 2>/dev/null
       echo "niri failed; its log is in $XS_TMP/niri-exit${XIOS_SESSION_SLOT:+-$XIOS_SESSION_SLOT}.log" ;;
  esac
  echo "ending the desktop: xios-session ${XIOS_SESSION_SLOT:+--slot $XIOS_SESSION_SLOT }stop"
  xios-session -d stop || nohup xios-session stop >/dev/null 2>&1 </dev/null &
  exit 0
fi

# ---------------------------------------------------------------------------
# root part: iosc, then the mobile part
# ---------------------------------------------------------------------------
: "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR (the session runtime dir) must be set}"
WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
IOSC_BIN="${IOSC_BIN:-$XS_PREFIX/local/bin/iosc}"
IOSC_LOGICAL="${IOSC_LOGICAL:-1440x1080}"
IOSC_LOG="${IOSC_LOG:-$XS_TMP/iosc.log}"
WSOCK="$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
SETSID="$XS_PREFIX/libexec/xios-setsid"
[ -x "$SETSID" ] || SETSID="$(command -v setsid || true)"
[ -n "$SETSID" ] || { echo "!! xios-setsid missing: install xios-session-stubs"; exit 1; }
AS_USER=""
if [ "$(id -u)" = 0 ]; then
  AS_USER="$LIBEXEC/xios-user-shell"
  [ -x "$AS_USER" ] || { echo "!! $AS_USER missing: reinstall xios-session"; exit 1; }
fi

echo "==> start iosc output compositor (logical $IOSC_LOGICAL) -> $IOSC_LOG"
nohup "$SETSID" env \
  XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
  IOSC_IGNORE_ACTIVE_SESSION=1 \
  IOSC_FULLSCREEN_TOPLEVELS="${IOSC_FULLSCREEN_TOPLEVELS-1}" \
  "$IOSC_BIN" -logical "$IOSC_LOGICAL" -s "$WAYLAND_DISPLAY" \
    -ddx-sock "$IOSC_DDX_SOCK" -json "$XIOS_JSON_PATH" \
    -input-sock "$IOSC_INPUT_SOCK" -clipboard-sock "$IOSC_CLIPBOARD_SOCK" \
    -wm-sock "$IOSC_WM_SOCK" ${IOSC_BACKGROUND_FPS:+-background-fps "$IOSC_BACKGROUND_FPS"} >"$IOSC_LOG" 2>&1 </dev/null &
ICPID=$!
for _ in $(seq 1 50); do
  [ -S "$WSOCK" ] && break
  kill -0 "$ICPID" 2>/dev/null || break
  sleep 0.2
done
[ -S "$WSOCK" ] || { echo "!! iosc did not create $WSOCK (see $IOSC_LOG)"; exit 1; }
chown mobile:mobile "$IOSC_DDX_SOCK" 2>/dev/null && chmod 0660 "$IOSC_DDX_SOCK" 2>/dev/null

if [ -n "$AS_USER" ]; then
  # tmp is sticky: mobile must own what it rewrites or replaces.
  chown -R mobile:mobile "$XDG_RUNTIME_DIR"
  chmod 0777 "$WSOCK" 2>/dev/null
  for f in "${XIOS_SESSION_STATUS_FILE:-}" "${XIOS_SESSION_ACTIVE_FILE:-}"; do
    [ -z "$f" ] || [ ! -f "$f" ] || chown mobile:mobile "$f"
  done
  rm -f "${XIOS_SYSINT_SOCK:-$XS_TMP/xios-sysint.sock}"
fi

# The Xios app's Settings > Desktop Scale: scale=auto or scale=<1 to 4>, the same setting
# KDE and GNOME read. niri takes it as the "iosc" output's scale when its config sets none
# (niri +ios7); auto, missing or invalid leaves niri on the host's scale (2 on the iPad).
XIOS_DESKTOP_SCALE="$(sed -n 's/^scale=//p' "$NIRI_USER_HOME/.config/xios/scale" 2>/dev/null | head -1)"
case "$XIOS_DESKTOP_SCALE" in
  ''|auto|*[!0-9.]*|.*|*.*.*) XIOS_DESKTOP_SCALE="" ;;
esac
echo "   desktop scale: ${XIOS_DESKTOP_SCALE:-auto} (Xios setting)"

echo "==> niri + noctalia + PipeWire as mobile -> $NIRI_LOG"
nohup "$SETSID" ${AS_USER:+"$AS_USER"} env \
  XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
  WAYLAND_DISPLAY="$WAYLAND_DISPLAY" \
  HOME="$NIRI_USER_HOME" \
  CFFIXED_USER_HOME="$NIRI_USER_HOME" \
  XDG_CONFIG_HOME="$NIRI_USER_HOME/.config" \
  XDG_DATA_HOME="$NIRI_USER_HOME/.local/share" \
  XDG_CACHE_HOME="$NIRI_USER_HOME/.cache" \
  XDG_STATE_HOME="$NIRI_USER_HOME/.local/state" \
  XDG_DATA_DIRS="$XS_PREFIX/share" \
  XDG_CONFIG_DIRS="$XS_JB/etc/xdg:$XS_PREFIX/etc/xdg" \
  TMPDIR="$NIRI_USER_HOME/tmp" \
  GSETTINGS_SCHEMA_DIR="$XS_PREFIX/share/glib-2.0/schemas" \
  XIOS_SYSINT_SOCK="${XIOS_SYSINT_SOCK:-$XS_TMP/xios-sysint.sock}" \
  XIOS_A11Y_SOCK="${XIOS_A11Y_SOCK:-}" \
  XIOS_SESSION_SLOT="${XIOS_SESSION_SLOT:-}" \
  XIOS_DESKTOP_SCALE="$XIOS_DESKTOP_SCALE" \
  LIBEXEC="$LIBEXEC" \
  PATH="$PATH" \
  dbus-run-session -- bash "$SCRIPT" --inner >"$NIRI_LOG" 2>&1 </dev/null &
echo "==> session started (pid $!)"
