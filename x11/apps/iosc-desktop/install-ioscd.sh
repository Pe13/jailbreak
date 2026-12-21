#!/usr/bin/env bash
# Install the ioscd launch daemon to the device. Builds the binary host-side, then
# scp's it + its launchd job and submits that. Run by the LEAD (touches the
# device); the generator + build are host-side and don't need this.
#
#   x11/apps/iosc-desktop/install-ioscd.sh
#
# device.env (repo root, gitignored) provides THEOS_DEVICE_IP / THEOS_DEVICE_PORT.
set -euo pipefail
_xt="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
while [ "$_xt" != / ] && [ ! -f "$_xt/linux-build/target-lib.sh" ]; do _xt="$(dirname "$_xt")"; done
. "$_xt/linux-build/target-lib.sh"
xios_load_target "${XIOS_TARGET:-rootless-1900}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/deploy-env.sh"   # IP/PORT/SSH_OPTS + ssh_/scp_ (loads device.env)

_x="$HERE"; while [ "$_x" != / ] && [ ! -f "$_x/lib/xlib.sh" ]; do _x="$(dirname "$_x")"; done
. "$_x/lib/xlib.sh"

# Rebuild when the sources moved on, not only when the binary is missing: the
# old "build if absent" test deployed whatever out/ioscd an earlier build left.
if xis_stale "$HERE/out/ioscd" "$HERE/src" "$HERE/sdk" "$HERE/ioscd-ent.xml" "$HERE/build-stub.sh"; then
  bash "$HERE/build-stub.sh"
fi

echo "==> copy ioscd -> $XIOS_PREFIX/usr/local/bin"
scp_ "$HERE/out/ioscd" "root@$IP:$XIOS_PREFIX/usr/local/bin/ioscd"
scp_ "$HERE/xios-start-a11y" "root@$IP:$XIOS_PREFIX/usr/local/bin/xios-start-a11y"
ssh_ "chmod 0755 $XIOS_PREFIX/usr/local/bin/ioscd $XIOS_PREFIX/usr/local/bin/xios-start-a11y"

echo "==> install the job and (re)submit it"
# ioscd is a submitted launchd job, not a LaunchDaemon (com.max.ioscd.plist explains why);
# xios-launchd-submit comes with the xios-launcher-tools package.
J=$XIOS_PREFIX/usr/share/xios/launchd/com.max.ioscd.plist
ssh_ "mkdir -p $XIOS_PREFIX/usr/share/xios/launchd"
scp_ "$HERE/com.max.ioscd.plist" "root@$IP:$J"
ssh_ "chown root:wheel $J; chmod 0644 $J; \
      launchctl bootout system $XIOS_PREFIX/Library/LaunchDaemons/com.max.ioscd.plist 2>/dev/null; \
      rm -f $XIOS_PREFIX/Library/LaunchDaemons/com.max.ioscd.plist; \
      $XIOS_PREFIX/usr/local/bin/xios-launchd-submit $J || echo 'xios-launchd-submit missing: install xios-launcher-tools'; \
      sleep 1; ls -l $XIOS_PREFIX/tmp/ioscd.sock 2>&1; \
      echo '--- ioscd.log ---'; tail -5 $XIOS_PREFIX/tmp/ioscd.log 2>/dev/null"
echo "==> ioscd installed. Control socket should be $XIOS_PREFIX/tmp/ioscd.sock"
