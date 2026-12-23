#!/usr/bin/env bash
# Regenerate the introspection data in this directory ON the iPad, then pin it.
#
# Why: g-ir-scanner compiles and runs a dumper linked to the library, which the Linux cross
# build can't (FIX_STRATEGIES, typelibs). The installed gobject-introspection 1.78.0+ios1
# scanner doesn't run on the iPad either: its _giscanner extension is built for the build
# host's Python 3.14 (wrong file name), and g-i 1.78 needs distutils, which Python 3.12+
# dropped. So this script builds that one extension for the iPad's Python 3.9 in a scratch
# directory, with the installed giscanner Python files, and scans with it.
#
# Outputs (written here, then sha256-pinned in SHA256SUMS, which the recipes check):
#   GLib-2.0 GObject-2.0 GModule-2.0 Gio-2.0 .gir.xz  -> libgirepository-1.0-dev (gobject-introspection.mk)
#   NM-1.0.gir.xz -> libnm-dev, NM-1.0.typelib -> gir1.2-nm-1.0 (networkmanager.mk)
# The GLib scans mirror gobject-introspection 1.78's gir/meson.build for an installed GLib
# (pkg-config, no GLib source dir); their typelibs came out byte-identical to the installed
# gir1.2-glib-2.0 1.78.0+ios1 ones (2026-12-10). The NM scan mirrors NetworkManager 1.58's
# gnome.generate_gir(): installed headers plus libnm's .c files, for the annotations.
#
# Needs on the iPad: gobject-introspection, libglib2.0-dev, libnm-dev, clang, ldid, python3.9
# and libpython3.9-dev (stock Procursus; this script does not install anything).
# Needs on the host: the setup trees of gobject-introspection and networkmanager in build_work.
# Usage: x11/linux-build/gir-data/regen.sh [root@<ipad>]
#   Without an argument the iPad is THEOS_DEVICE_IP from the repo's gitignored device.env.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
if [ -z "${1:-}" ] && [ -f "$HERE/../../../device.env" ]; then
  set -a; . "$HERE/../../../device.env"; set +a
fi
DEV="${1:-root@${THEOS_DEVICE_IP:?pass root@<ipad> or set THEOS_DEVICE_IP in device.env}}"
W=${XIOS_PROCURSUS:-/home/pi/repos/Procursus-roothide}/build_work/iphoneos-arm64-rootless/1900
GI=$W/gobject-introspection
NM=$W/networkmanager
S=/var/jb/var/mobile/tmp/gir-regen
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=8 "$DEV")
LOCAL="${XDG_CACHE_HOME:-$HOME/.cache}/xios-gir-regen"
rm -rf "$LOCAL" && mkdir -p "$LOCAL"

# libnm's sources as its meson lists them, plus the two generated enum-type files
python3 - "$NM" > "$LOCAL/nm-sources.txt" <<'PY'
import re, sys
root = sys.argv[1]
def files(path, var):
    t = open(f"{root}/{path}").read()
    m = re.search(var + r"\s*=\s*files\((.*?)\)", t, re.S)
    return [path.rsplit('/', 1)[0] + '/' + f for f in re.findall(r"'([^']+)'", m.group(1))]
out = (files('src/libnm-core-impl/meson.build', 'libnm_core_settings_sources')
       + files('src/libnm-core-impl/meson.build', 'libnm_core_impl_sources')
       + files('src/libnm-client-impl/meson.build', 'libnm_client_impl_sources')
       + ['build/src/libnm-core-public/nm-core-enum-types.c',
          'build/src/libnm-client-public/nm-enum-types.c'])
print('\n'.join(out))
PY
(cd "$NM" && tar cf "$LOCAL/nm-src.tar" -T "$LOCAL/nm-sources.txt")
(cd "$GI" && tar cf "$LOCAL/gi.tar" gir/glib-2.0.c gir/gobject-2.0.c gir/gmodule-2.0.c gir/gio-2.0.c \
    giscanner/giscannermodule.c giscanner/sourcescanner.c giscanner/sourcescanner.h \
    -C build giscanner/scannerlexer.c giscanner/scannerparser.c giscanner/scannerparser.h config.h)

"${SSH[@]}" "rm -rf $S && mkdir -p $S/out $S/nm $S/gi"
scp -q -o BatchMode=yes "$LOCAL/nm-src.tar" "$LOCAL/gi.tar" "$LOCAL/nm-sources.txt" "$DEV:$S/"

"${SSH[@]}" sh -s "$S" <<'EOSH'
set -e
S=$1; O=$S/out
export PATH=/var/jb/usr/bin:/var/jb/bin:/var/jb/usr/sbin:$PATH
cd $S/nm && tar xf ../nm-src.tar
cd $S/gi && tar xf ../gi.tar
# a private scanner: the installed giscanner Python files plus a Python 3.9 _giscanner
mkdir -p $S/scan/bin $S/scan/lib
cp -a /var/jb/usr/lib/gobject-introspection $S/scan/lib/
rm -f $S/scan/lib/gobject-introspection/giscanner/_giscanner.*.so
sed '1s|.*|#!/var/jb/usr/bin/python3.9|' /var/jb/usr/bin/g-ir-scanner > $S/scan/bin/g-ir-scanner
cd $S/gi
clang -target arm64-apple-ios16.0 -O1 -bundle -undefined dynamic_lookup -I. -Igiscanner \
  -I/var/jb/usr/include/python3.9 -fvisibility=hidden '-D_GI_EXTERN=__attribute__((visibility("default"))) extern' \
  -Wno-unused-parameter -Wno-missing-field-initializers \
  giscanner/giscannermodule.c giscanner/sourcescanner.c giscanner/scannerlexer.c giscanner/scannerparser.c \
  $(pkg-config --cflags --libs glib-2.0 gobject-2.0 gio-2.0 gmodule-2.0) -Wl,-rpath,/var/jb/usr/lib \
  -o $S/scan/lib/gobject-introspection/giscanner/_giscanner.cpython-39-darwin.so
ldid -S $S/scan/lib/gobject-introspection/giscanner/_giscanner.cpython-39-darwin.so
# libpcre2-8 leaves SLJIT_UPDATE_WX_FLAGS undefined in the flat namespace; a no-op satisfies it
printf 'void SLJIT_UPDATE_WX_FLAGS(void*a,void*b,int c){(void)a;(void)b;(void)c;}\n' > $S/sljit.c
clang -target arm64-apple-ios16.0 -dynamiclib -o $S/sljit.dylib $S/sljit.c -install_name $S/sljit.dylib
ldid -S $S/sljit.dylib
printf '#!/var/jb/bin/sh\nexec /var/jb/usr/bin/clang -target arm64-apple-ios16.0 "$@"\n' > $S/clang-ios
chmod +x $S/clang-ios
export CC=$S/clang-ios DYLD_LIBRARY_PATH=/var/jb/usr/lib DYLD_INSERT_LIBRARIES=$S/sljit.dylib
A=$S/gi/gir
I=/var/jb/usr/include/glib-2.0; L=/var/jb/usr/lib/glib-2.0/include; U=/var/jb/usr/include/gio-unix-2.0
SC="python3.9 $S/scan/bin/g-ir-scanner --no-libtool --quiet --reparse-validate --add-include-path $O --sources-top-dirs=$S/nm --sources-top-dirs=$S/gi --sources-top-dirs=/var/jb/usr/include"
CF="-I$I -I$L"
lst() { ls $1 | sort | grep -v autocleanups.h; }
cd $O
$SC --output=GLib-2.0.gir --identifier-prefix=G --symbol-prefix=g --symbol-prefix=glib --c-include=glib.h \
  --namespace=GLib --nsversion=2.0 --library=glib-2.0 --library=gobject-2.0 --external-library --pkg=glib-2.0 \
  --cflags-begin $CF -DGLIB_COMPILATION -DGOBJECT_COMPILATION -D__G_I18N_LIB_H__ -DGETTEXT_PACKAGE=Dummy --cflags-end \
  $I/gobject/gobject-visibility.h $I/gobject/glib-types.h $L/glibconfig.h $I/glib-unix.h $(lst "$I/glib/*.h") $A/glib-2.0.c
$SC --output=GObject-2.0.gir --identifier-prefix=G --c-include=glib-object.h --namespace=GObject --nsversion=2.0 \
  --library=gobject-2.0 --external-library --pkg=gobject-2.0 --include-uninstalled=$O/GLib-2.0.gir \
  --cflags-begin $CF -DGLIB_COMPILATION -DGOBJECT_COMPILATION --cflags-end \
  $(lst "$I/gobject/*.h" | grep -v -E "/(glib-types|gvaluecollector|glib-enumtypes)\.h$") $A/gobject-2.0.c
$SC --output=GModule-2.0.gir --identifier-prefix=G --symbol-prefix=g --c-include=gmodule.h --namespace=GModule \
  --nsversion=2.0 --library=gmodule-2.0 --external-library --pkg=gmodule-2.0 --include-uninstalled=$O/GLib-2.0.gir \
  --cflags-begin $CF -DGMODULE_COMPILATION --cflags-end $I/gmodule.h $A/gmodule-2.0.c
UH=$(lst "$U/gio/*.h")
$SC --output=Gio-2.0.gir --identifier-prefix=G --symbol-prefix=g --c-include=gio/gio.h --namespace=Gio --nsversion=2.0 \
  --library=gio-2.0 --external-library --pkg=gio-2.0 --pkg=gio-unix-2.0 \
  $(for h in $UH; do echo --c-include=gio/$(basename $h); done) --include-uninstalled=$O/GObject-2.0.gir \
  --cflags-begin $CF -DGIO_COMPILATION -DG_SETTINGS_ENABLE_BACKEND --cflags-end \
  $(lst "$I/gio/*.h") $UH $A/gio-2.0.c
$SC --warn-all --include=Gio-2.0 --namespace=NM --nsversion=1.0 --identifier-prefix=NM --symbol-prefix=nm \
  --c-include=NetworkManager.h --pkg-export=libnm --pkg=libnm --pkg=gio-2.0 -L/var/jb/usr/lib --library=nm \
  --output=NM-1.0.gir \
  --cflags-begin $(pkg-config --cflags libnm) -UGLIB_VERSION_MIN_REQUIRED -UGLIB_VERSION_MAX_ALLOWED \
  -DNETWORKMANAGER_COMPILATION --cflags-end \
  $(ls /var/jb/usr/include/libnm/*.h | sort) $(sed "s|^|$S/nm/|" $S/nm-sources.txt)
for n in GLib-2.0 GObject-2.0 GModule-2.0 Gio-2.0 NM-1.0; do g-ir-compiler --includedir $O $n.gir -o $n.typelib; done
# check: the GLib typelibs should match the installed gir1.2-glib-2.0 ones
for n in GLib-2.0 GObject-2.0 GModule-2.0 Gio-2.0; do
  cmp -s $n.typelib /var/jb/usr/lib/girepository-1.0/$n.typelib && echo "$n.typelib matches installed" \
    || echo "WARNING: $n.typelib differs from the installed one"
done
EOSH

scp -q -o BatchMode=yes "$DEV:$S/out/*.gir" "$DEV:$S/out/NM-1.0.typelib" "$LOCAL/"
"${SSH[@]}" "rm -rf $S"
for n in GLib-2.0 GObject-2.0 GModule-2.0 Gio-2.0 NM-1.0; do xz -9 -c "$LOCAL/$n.gir" > "$HERE/$n.gir.xz"; done
cp "$LOCAL/NM-1.0.typelib" "$HERE/"
(cd "$HERE" && sha256sum GLib-2.0.gir.xz GObject-2.0.gir.xz GModule-2.0.gir.xz Gio-2.0.gir.xz NM-1.0.gir.xz NM-1.0.typelib > SHA256SUMS)
rm -rf "$LOCAL"
cat "$HERE/SHA256SUMS"
