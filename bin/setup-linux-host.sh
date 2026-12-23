#!/usr/bin/env bash
# Set up a Linux machine to build this repo's packages. Safe to run again: it installs what is
# missing and leaves the rest alone. (macOS needs its own script; this one refuses to run there.)
#
#   bin/setup-linux-host.sh --list                 the tool groups
#   bin/setup-linux-host.sh base rust              install these groups
#   bin/setup-linux-host.sh --for niri,btop        install what these recipes need
#   bin/setup-linux-host.sh --check [group...]     only report; exit 1 if something is missing
#
#   --yes           don't ask before running the package manager
#   --no-packages   never run the package manager, only print the command
#
# "base" is always included. Groups add up: the ones chosen so far are remembered, so --check
# without names checks them, and a later run with another group only adds that one.
#
# Distro packages come from x11/tools/linux-host/packages.txt (Arch, Debian/Ubuntu, Fedora). What
# distros don't have, or have without a patch we need, goes in ~/xios-toolchains (override with
# XIOS_TOOLCHAINS) at pinned versions. A tool that is already on the system is used if it passes
# this script's test for it. Recipes look for the cross compiler in ~/cctools, so on a new machine
# that is a link into ~/xios-toolchains.
#
# To update a tool, change its pin here. We follow the newest stable release; a package that
# breaks with it gets updated or patched, the tool is not held back (owner, 2026-12-17).
set -euo pipefail

REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
DATA=$REPO/x11/tools/linux-host
TC=${XIOS_TOOLCHAINS:-$HOME/xios-toolchains}
DL=$HOME/.cache/xios-host-dl
CCTOOLS=$HOME/cctools
STATE=$TC/.setup-groups
TRIPLE=aarch64-apple-darwin
JOBS=$(nproc)

# --- pins -------------------------------------------------------------------------------------
MESON_V=1.12.1
MESON_SHA=ab0a6ca09f8ef70c564c8241fb5a23957886a0b53fb58412b5e07eaf07dba743
CCTOOLS_PORT_URL=https://github.com/tpoechtrager/cctools-port
CCTOOLS_PORT_REV=19383894833e22f5c41c82cacbcf2e9f5aac93da
LDID_URL=https://github.com/ProcursusTeam/ldid
LDID_REV=18255c55405ab1702d8677bf42018eadc76e0b87
IOS_SDK_V=16.5
IOS_SDK_URL=https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS16.5.sdk.tar.xz
IOS_SDK_SHA=5e0fd3f01266cce4ce012d4a99b38eb56578fca40d09edc81cd83dee958202fb
MACOS_SDK_URL=https://github.com/phracker/MacOSX-SDKs/releases/download/11.3/MacOSX11.3.sdk.tar.xz
MACOS_SDK_SHA=cd4f08a75577145b8f05245a2975f7c81401d75e9535dcffbb879ee1deefcbf4
NODE_V=26.13.1
NODE_MIN=22
# shellcheck disable=SC2034  # used through ${!sha}
NODE_SHA_x64=5c063e46bab0fbc1c17cc445d7ff129cbdcd0471be6ed83b6ab864f8143bc864
# shellcheck disable=SC2034
NODE_SHA_arm64=89e1853138db51e8b82d3e98ba9c0d3f2956a28e5e55ea1b7e12d25aae92d5dd
THEOS_URL=https://github.com/roothide/theos.git
THEOS_REV=d4826f4e54127cfe1de88103b69b92107591c05b
SWIFT_V=$(sed -n 's/^SWIFT_V=//p' "$REPO/x11/tools/install-swift-toolchain.sh")  # pinned there
TRIEHASH_REV=e0bd5e08395bcd5ae105ad279d8d3ba67e8b738b
TRIEHASH_SHA=dc80a38d3608a695aeca51011bf0fb8b1350c29d7ed5521516c149e46ff7da11
CARGO_C_V=0.10.23  # or a later 0.10
CLANG_MIN=19

# --- groups: description, the tools each one adds to the distro packages, what it builds on -----
GROUPS_ALL=(base desktop docs web rust cargo-c go skia swift node lto theos)
declare -A DESC=(
	[base]="C/C++ cross compiler, iOS and macOS SDKs, ldid, meson, build tools (always)"
	[desktop]="GTK, GNOME, KDE, Xfce and Wayland programs"
	[docs]="manuals and API docs (doxygen, Sphinx)"
	[web]="WebKitGTK and Firefox"
	[rust]="Rust with the iOS target (niri, alacritty, librsvg, mozjs, ...)"
	[cargo-c]="cargo-c, for rav1e (built from source)"
	[go]="Go (nwg-look, go-toolchain)"
	[skia]="gn, for Skia"
	[swift]="Swift 6.4 and the iOS 27.2 SDK (5 GB; also Firefox, rustc, go-toolchain)"
	[node]="Node.js, for Firefox"
	[theos]="Theos with our Swift toolchain: KeyRemap, the SpringBoard tweaks"
	[lto]="our ld64 with link-time optimisation, as the default linker"
)
declare -A TOOLS=(
	[base]="cctools macos_sdk ldid meson triehash" [rust]="rust_ios" [cargo-c]="cargo_c"
	[swift]="swift" [node]="node" [theos]="theos theos_toolchain" [lto]="ld_lto"
)
declare -A NEEDS=([web]="desktop" [cargo-c]="rust" [theos]="swift")
# A recipe needs a group when it, or a recipe it depends on, matches this (--for)
declare -A MATCH=(
	[desktop]='wayland-scanner|wayland-protocols|glib-|GLIB|g-ir-|valac?\b|sassc|itstool|intltool|QT6_HOST|KF6_'
	[docs]='\bdoxygen|sphinx|docutils|rst2'
	[web]='ruby|unifdef|firefox-setup'
	[rust]='\b(cargo|rustc|rustup) '
	[cargo-c]='cargo c(build|install)'
	[go]='\bgo build|command -v go\b'
	[skia]='\bgn gen|\bgn '
	[swift]='XIOS_SWIFT|xios-toolchains/swift'
	[node]='xios-toolchains/node'
	[theos]='XIOS_THEOS_STAGE'
)

# --- output and helpers -------------------------------------------------------------------------
say() { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

fetch() { # url sha256 -> prints the cached file
	local f=$DL/${1##*/}
	mkdir -p "$DL"
	if [ ! -f "$f" ] || ! echo "$2  $f" | sha256sum -c --quiet >/dev/null 2>&1; then
		say "downloading ${1##*/}" >&2
		curl -fL --retry 3 -sS -o "$f.part" "$1"
		echo "$2  $f.part" | sha256sum -c --quiet >/dev/null || die "${1##*/}: wrong checksum"
		mv "$f.part" "$f"
	fi
	printf '%s\n' "$f"
}

checkout() { # url rev dir: a clone at exactly that commit
	if [ ! -d "$3/.git" ]; then
		[ -e "$3" ] && die "$3 exists and is not a git clone; move it away first"
		git clone -q "$1" "$3"
	fi
	[ "$(git -C "$3" rev-parse HEAD)" = "$2" ] && return 0
	# By id: a commit that a force-push took off its branch isn't in a normal clone
	git -C "$3" cat-file -e "$2^{tree}" 2>/dev/null || git -C "$3" fetch -q origin "$2" \
		|| die "$1 no longer has commit $2: choose a new one at the top of this script"
	git -C "$3" checkout -q "$2"
}

tmpdir() { mktemp -d "${TMPDIR:-/tmp}/xios-host.XXXXXX"; }

# --- distro packages ----------------------------------------------------------------------------
detect_distro() {
	local id='' id_like=''
	[ -r /etc/os-release ] && { id=$(. /etc/os-release; echo "${ID:-}"); id_like=$(. /etc/os-release; echo "${ID_LIKE:-}"); }
	case " $id $id_like " in
	*" arch "*) DISTRO=arch COL=2 PM=(pacman -S --needed) YES=(--noconfirm) ;;
	*" debian "*|*" ubuntu "*) DISTRO=debian COL=3 PM=(apt-get install) YES=(-y) ;;
	*" fedora "*) DISTRO=fedora COL=4 PM=(dnf install) YES=(-y) ;;
	*) DISTRO=unknown COL=0 ;;
	esac
	SUDO=(); [ "$(id -u)" = 0 ] || SUDO=(sudo)
}

packages_of() { # group... -> names for this distro
	local want=" $* "
	awk -F'|' -v want="$want" -v col="$COL" '
		/^[ \t]*(#|$)/ {next} {g=$1; gsub(/[ \t]/,"",g); if (index(want," " g " ")) print $col}' \
		"$DATA/packages.txt" | tr ' \t' '\n\n' | grep -vE '^(-)?$' | sort -u
}

missing_packages() {
	local p names
	names=$(packages_of "$@")
	# These are often installed from upstream or with cargo, which is as good
	for p in rustup cbindgen; do ! have $p || names=$(grep -vx $p <<<"$names") || true; done
	[ -n "$names" ] || return 0
	case $DISTRO in
	arch) # shellcheck disable=SC2086
		pacman -T $names || true ;;
	debian) for p in $names; do
			[ "$(dpkg-query -W -f '${db:Status-Status}' "$p" 2>/dev/null)" = installed ] || echo "$p"
		done ;;
	fedora) for p in $names; do rpm -q --whatprovides "$p" >/dev/null 2>&1 || echo "$p"; done ;;
	esac
}

install_packages() {
	local miss cmd answer
	[ "$DISTRO" = unknown ] && { warn "unknown distro: install the packages of $DATA/packages.txt by hand"; return 0; }
	mapfile -t miss < <(missing_packages "$@")
	[ ${#miss[@]} = 0 ] && { say "distro packages: all installed"; return 0; }
	cmd=("${SUDO[@]}" "${PM[@]}" "${miss[@]}")
	step "${#miss[@]} distro packages are missing"
	say "  ${cmd[*]}"
	[ "$NOPKG" = 1 ] && { PKG_LEFT=1; return 0; }
	if [ "$ASSUME_YES" = 1 ]; then
		cmd=("${SUDO[@]}" "${PM[@]}" "${YES[@]}" "${miss[@]}")
	else
		[ -t 0 ] || die "run that command yourself, or pass --yes"
		read -rp "Run it now? [y/N] " answer
		[[ $answer == [yY]* ]] || { PKG_LEFT=1; return 0; }
	fi
	"${cmd[@]}"
	hash -r
}

# --- tools: check_X prints what it found and returns 0 if usable; install_X puts it in place -----
ios_cc() { "$TRIPLE-clang$1" -arch arm64 -isysroot "$CCTOOLS/SDK/iPhoneOS.sdk" -miphoneos-version-min=16.0 "${@:2}"; }

check_cctools() {
	local d rc=0
	have "$TRIPLE-clang" && [ -d "$CCTOOLS/SDK/iPhoneOS.sdk/usr" ] || { echo "no $TRIPLE-clang or iOS SDK in $CCTOOLS"; return 1; }
	d=$(tmpdir)
	printf '#include <string>\n#include <iostream>\nint main(){std::cout << std::string("x"); return 0;}\n' > "$d/t.cc"
	ios_cc ++ "$d/t.cc" -o "$d/t" > "$d/log" 2>&1 && "$TRIPLE-otool" -L "$d/t" | grep -q libSystem || rc=1
	if [ $rc = 0 ]; then echo "$(readlink -f "$CCTOOLS"), host clang $(clang -dumpversion)"
	else echo "can't build a C++ program for iOS: $(grep -m1 error "$d/log" || tail -n1 "$d/log")"; fi
	rm -r "$d"
	return $rc
}
install_cctools() {
	local port=$TC/cctools-port ex sdk t f major
	major=$(clang -dumpversion 2>/dev/null | cut -d. -f1) || true
	[ "${major:-0}" -ge $CLANG_MIN ] || warn "clang ${major:-?} is older than $CLANG_MIN: many packages won't compile (see https://apt.llvm.org)"
	[ -e "$CCTOOLS" ] && [ ! -L "$CCTOOLS" ] && die "$CCTOOLS exists but doesn't work; move it away first"
	sdk=$(fetch "$IOS_SDK_URL" "$IOS_SDK_SHA")
	checkout "$CCTOOLS_PORT_URL" "$CCTOOLS_PORT_REV" "$port"
	ex=$port/usage_examples/ios_toolchain
	git -C "$port" checkout -q -- "$ex/build.sh"
	# Without its own ldid: we don't use it, and it doesn't compile with GCC 16's headers
	sed -i -e "s/^TRIPLE=.*/TRIPLE=\"$TRIPLE\"/" \
		-e '/^echo ".*building ldid/,/^echo ".*building apple-libdispatch/{/apple-libdispatch/!d}' "$ex/build.sh"
	say "building cctools and ld64 (several minutes); log: $TC/cctools-build.log"
	(unset CC CXX CFLAGS CXXFLAGS LDFLAGS; "$ex/build.sh" "$sdk" arm64) > "$TC/cctools-build.log" 2>&1 \
		|| { tail -n 25 "$TC/cctools-build.log" >&2; die "cctools didn't build"; }
	mkdir -p "$TC/cctools/bin" "$TC/cctools/SDK"
	[ "$TC/cctools" -ef "$CCTOOLS" ] || ln -sfn "$TC/cctools" "$CCTOOLS"
	ln -sfn "$ex/target/SDK/iPhoneOS$IOS_SDK_V.sdk" "$CCTOOLS/SDK/iPhoneOS.sdk"
	for t in "$ex"/target/bin/*; do
		f=${t##*/}
		# ldid: not cctools-port's (see install_ldid). clang: wrapped below.
		case $f in ldid|dsymutil|"$TRIPLE"-clang*) ;; *) ln -sf "$t" "$CCTOOLS/bin/$f" ;; esac
	done
	# Some host clangs don't pick libc++ for this target by themselves
	for f in "" ++; do
		printf '#!/bin/bash\nexec %s $([ "$CLANG_VERBOSE_ENABLE" = "1" ] && echo -v) -stdlib=libc++%s "$@"\n' \
			"$ex/target/bin/$TRIPLE-clang$f" "${f:+ -lc++}" > "$CCTOOLS/bin/$TRIPLE-clang$f"
		chmod +x "$CCTOOLS/bin/$TRIPLE-clang$f"
	done
}

check_macos_sdk() {
	[ -d "$CCTOOLS/SDK/MacOSX.sdk/usr/include" ] || { echo "no $CCTOOLS/SDK/MacOSX.sdk"; return 1; }
	echo "macOS $(grep -oE '"Version":"[0-9.]+"' "$CCTOOLS/SDK/MacOSX.sdk/SDKSettings.json" | head -n1 | tr -dc '0-9.')"
}
install_macos_sdk() {
	local f; f=$(fetch "$MACOS_SDK_URL" "$MACOS_SDK_SHA")
	mkdir -p "$TC/sdks"; tar -xf "$f" -C "$TC/sdks"
	ln -sfn "$TC/sdks/MacOSX11.3.sdk" "$CCTOOLS/SDK/MacOSX.sdk"
}

check_ldid() {
	have ldid || { echo "not found"; return 1; }
	local v; v=$(ldid 2>&1 | head -n1) || true
	[[ $v == *procursus* ]] || { echo "$(command -v ldid) isn't Procursus's ldid"; return 1; }
	echo "${v##* }"
}
install_ldid() {
	checkout "$LDID_URL" "$LDID_REV" "$TC/ldid"
	make -C "$TC/ldid" -j"$JOBS" > "$TC/ldid-build.log" 2>&1 || { tail -n 15 "$TC/ldid-build.log" >&2; die "ldid didn't build"; }
	ln -sf "$TC/ldid/ldid" "$TC/bin/ldid"
}

# A stock meson of the right version isn't enough (linux-host/meson), so ask it to do a check
check_meson() {
	have meson || { echo "not found"; return 1; }
	local v d rc=0; v=$(meson --version)
	[ "$(printf '%s\n%s\n' "$MESON_V" "$v" | sort -V | head -n1)" = "$MESON_V" ] || { echo "$v is older than $MESON_V"; return 1; }
	have "$TRIPLE-clang" || { echo "$v, but there is no cross compiler to test it with"; return 1; }
	d=$(tmpdir)
	printf "project('t','c')\nassert(meson.get_compiler('c').compiles('int main(void){return 0;}'))\n" > "$d/meson.build"
	printf "[host_machine]\nsystem='darwin'\ncpu_family='aarch64'\ncpu='arm64'\nendian='little'\n[binaries]\nc=['%s','-arch','arm64','-isysroot','%s','-miphoneos-version-min=16.0']\n" \
		"$TRIPLE-clang" "$CCTOOLS/SDK/iPhoneOS.sdk" > "$d/cross.txt"
	(unset CC CFLAGS LDFLAGS CPPFLAGS; meson setup --cross-file "$d/cross.txt" "$d/b" "$d") > "$d/log" 2>&1 || rc=1
	if [ $rc = 0 ]; then echo "$v ($(readlink -f "$(command -v meson)"))"
	else echo "$v at $(command -v meson) fails with the iOS compiler (our patch is missing)"; fi
	rm -r "$d"
	return $rc
}
install_meson() {
	local f d=$TC/meson-$MESON_V p
	f=$(fetch "https://github.com/mesonbuild/meson/releases/download/$MESON_V/meson-$MESON_V.tar.gz" "$MESON_SHA")
	[ -d "$d" ] && rm -r "$d"
	tar -xf "$f" -C "$TC"
	for p in "$DATA"/meson/*.patch; do patch -s -f -p1 -d "$d" < "$p" || die "$(basename "$p") doesn't apply to meson $MESON_V"; done
	ln -sf "$d/meson.py" "$TC/bin/meson"
}

check_triehash() { have triehash && command -v triehash || { echo "not found"; return 1; }; }
install_triehash() {
	install -m755 "$(fetch "https://raw.githubusercontent.com/julian-klode/triehash/$TRIEHASH_REV/triehash.pl" "$TRIEHASH_SHA")" "$TC/bin/triehash"
}

check_rust_ios() {
	have rustup || { echo "no rustup"; return 1; }
	have cargo && rustup target list --installed 2>/dev/null | grep -qx aarch64-apple-ios || { echo "no toolchain with aarch64-apple-ios"; return 1; }
	rustc --version
}
install_rust_ios() {
	# Fedora's package has only the installer
	have rustup || { have rustup-init && rustup-init -y --no-modify-path --profile default; }
	have rustup || die "rustup is missing: install the distro packages of the rust group first"
	rustup toolchain install stable --profile default --target aarch64-apple-ios
	rustup default >/dev/null 2>&1 || rustup default stable
	rustup target add aarch64-apple-ios
}

check_cargo_c() { have cargo-cbuild && cargo-cbuild --version || { echo "not found"; return 1; }; }
install_cargo_c() { cargo install cargo-c --locked --version "^$CARGO_C_V"; }

check_node() {
	local n=$TC/node/bin/node v
	[ -x "$n" ] || { echo "no $n"; return 1; }
	v=$("$n" --version) && echo "$v ($(readlink -f "$n"))"
}
install_node() { # recipes use this path, so a good system node is linked there
	local v a=x64 sha
	v=$(node --version 2>/dev/null | tr -d v | cut -d. -f1) || true
	if [ "${v:-0}" -ge $NODE_MIN ]; then
		mkdir -p "$TC/node/bin"; ln -sf "$(command -v node)" "$TC/node/bin/node"; return
	fi
	[ "$(uname -m)" = aarch64 ] && a=arm64
	sha=NODE_SHA_$a
	tar -xf "$(fetch "https://nodejs.org/dist/v$NODE_V/node-v$NODE_V-linux-$a.tar.xz" "${!sha}")" -C "$TC"
	ln -sfn "$TC/node-v$NODE_V-linux-$a" "$TC/node"
}

theos_dir() { # the one in use, or where it would go
	local d; for d in "${THEOS:-}" "$HOME/theos" "$TC/theos"; do [ -n "$d" ] && [ -d "$d/makefiles" ] && { echo "$d"; return; }; done
	echo "$TC/theos"
}
check_theos() {
	local t; t=$(theos_dir)
	[ -d "$t/makefiles" ] || { echo "not found"; return 1; }
	[ -d "$t/sdks/iPhoneOS$IOS_SDK_V.sdk/usr" ] || { echo "$t has no iPhoneOS$IOS_SDK_V.sdk"; return 1; }
	echo "$t"
}
# Theos wants its toolchain in $THEOS/toolchain/linux: iphone/bin (clang, swiftc, ld, ...),
# iphone/lib/swift (the iOS resource dir) and host (the Linux Swift). We put links to the Swift
# toolchain there, and a marker file naming it. A toolchain without the marker isn't ours: it is
# reported and never touched.
theos_other_toolchain() { # prints the directory of a toolchain we didn't put there
	local l=$1/toolchain/linux
	if [ -e "$1/toolchain/swift/bin" ]; then echo "$1/toolchain/swift"  # Theos prefers this one
	elif [ ! -f "$l/.xios-toolchain" ] && { [ -e "$l/iphone" ] || [ -e "$l/host" ]; }; then echo "$l"
	else return 1; fi
}
check_theos_toolchain() {
	local t l d v other; t=$(theos_dir) l=$t/toolchain/linux
	if other=$(theos_other_toolchain "$t"); then
		v=$l/iphone/bin; [ "$other" = "$l" ] || v=$other/bin
		v=$("$v/swiftc" --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*[0-9]\).*/\1/p' | head -n1) || true
		if [ "$(printf '%s\n' "$SWIFT_V" "${v:-0}" | sort -V | head -n1)" = "$SWIFT_V" ]; then
			echo "$other, Swift $v (not ours)"; return
		fi
		echo "Theos already has a toolchain in $other, and our packages can't use it: its Swift is ${v:-broken (it does not run)}, they need $SWIFT_V or newer. Move it away and run: bin/setup-linux-host.sh theos"
		return 1
	fi
	[ -f "$l/.xios-toolchain" ] || { echo "$t has no toolchain"; return 1; }
	d=$(swift_dir) || { echo "$t: the Swift toolchain it links to is missing"; return 1; }
	[ "$(cat "$l/.xios-toolchain")" = "$d" ] || { echo "$t links to $(cat "$l/.xios-toolchain"), not $d"; return 1; }
	[ -x "$l/iphone/bin/ldid" ] && [ -x "$l/iphone/bin/ld" ] || { echo "$l/iphone/bin has no ld or ldid"; return 1; }
	v=$("$l/iphone/bin/swiftc" --version 2>&1) || { echo "$t: swiftc doesn't run: $(tail -n1 <<<"$v")"; return 1; }
	echo "$t -> $d"
}
install_theos_toolchain() {
	local t l d f other; t=$(theos_dir) l=$t/toolchain/linux
	other=$(theos_other_toolchain "$t") && die "$(check_theos_toolchain)"
	d=$(swift_dir) || die "the Swift toolchain is missing"
	mkdir -p "$l/iphone/bin" "$l/iphone/lib" "$t/sdks"
	echo "$d" > "$l/.xios-toolchain"
	# Scripts, not links: ios-clang and ios-swiftc find their toolchain from their own path
	for f in clang clang++ swift swiftc; do
		printf '#!/bin/sh\nexec "%s" "$@"\n' "$d/bin/ios-$f" > "$l/iphone/bin/$f"
		chmod +x "$l/iphone/bin/$f"
	done
	for f in "$d"/darwin-tools/*; do ln -sf "$f" "$l/iphone/bin/"; done
	for f in ldid dsymutil; do ! have $f || ln -sf "$(command -v $f)" "$l/iphone/bin/$f"; done
	ln -sfn "$d/usr/lib/swift-ios" "$l/iphone/lib/swift"
	ln -sfn "$d/usr" "$l/host"
	# Theos takes the newest SDK in this folder, and Swift 6.4 needs its own
	for f in "$d"/sdk/iPhoneOS*.sdk; do
		[ -e "$t/sdks/${f##*/}" ] && [ ! -L "$t/sdks/${f##*/}" ] || ln -sfn "$f" "$t/sdks/${f##*/}"
	done
}

swift_dir() { # where the pinned one is installed
	[ -f "$HOME/xios-toolchains/swift-$SWIFT_V/.xios-toolchain" ] && echo "$HOME/xios-toolchains/swift-$SWIFT_V"
}
check_swift() {
	local d; d=$(swift_dir) || { echo "not found"; return 1; }
	# make-swift-sdk.sh names its patch level; the install script updates an older SDK in place
	local lvl; lvl=$(grep -o -m1 '\.xios-patched-[0-9]*' "$REPO/x11/tools/make-swift-sdk.sh")
	set -- "$d"/sdk/*/"$lvl"
	[ -e "$1" ] || { echo "$d: its iOS SDK is older than our patches ($lvl)"; return 1; }
	cat "$d/.xios-toolchain"
}
install_swift() { "$REPO/x11/tools/install-swift-toolchain.sh"; }

check_ld_lto() {
	have "$TRIPLE-ld" || { echo "no $TRIPLE-ld"; return 1; }
	local v; v=$("$TRIPLE-ld" -v 2>&1) || true
	grep -q 'LTO support' <<<"$v" || { echo "the default ld64 has no LTO (or its LLVM is gone)"; return 1; }
	grep -m1 'LTO support' <<<"$v"
}
install_ld_lto() {
	# .../cctools-port/usage_examples/ios_toolchain/target/bin/<tool>
	CCTOOLS_PORT=$(readlink -f "$(dirname "$(readlink -f "$CCTOOLS/bin/$TRIPLE-lipo")")/../../../..") \
		"$REPO/x11/tools/install-cctools-lto.sh"
}

# --- which groups ---------------------------------------------------------------------------------
procursus_dir() { # the tree sync-procursus.py has synced (it leaves a manifest), or the usual place
	local d up; up=$(dirname "$REPO")
	for d in "${XIOS_PROCURSUS:-}" "$up/Procursus-roothide" "$up/Procursus"; do
		[ -n "$d" ] && [ -f "$d/.xios-sync.json" ] && { echo "$d"; return; }
	done
	echo "${XIOS_PROCURSUS:-$up/Procursus-roothide}"
}
groups_for() { # recipe names -> groups, through their make prerequisites
	local proc; proc=$(procursus_dir)
	local g patterns=""
	for g in "${!MATCH[@]}"; do patterns+="$g"$'\t'"${MATCH[$g]}"$'\n'; done
	PATTERNS=$patterns python3 - "$REPO/x11/linux-build/recipes" "$proc/makefiles" "$@" <<'PY'
import os, re, sys
ours, theirs, want = sys.argv[1], sys.argv[2], sys.argv[3:]
text = {}
for d in (theirs, ours):  # ours win
    if os.path.isdir(d):
        for f in os.listdir(d):
            if f.endswith(".mk"):
                s = open(os.path.join(d, f), errors="replace").read()
                text[f[:-3]] = "\n".join(l for l in s.splitlines() if not l.lstrip().startswith("#"))
deps, home = {}, {}
for name, s in text.items():
    for m in re.finditer(r"^([\w.+-]+):(?![=:])([^=\n]*)$", s.replace("\\\n", " "), re.M):
        t = re.sub(r"-(setup|package|stage)$", "", m[1])
        home.setdefault(t, name)
        deps.setdefault(t, set()).update(re.sub(r"-(setup|package)$", "", x) for x in m[2].split() if "$" not in x)
unknown = [w for w in want if w not in text and w not in deps]
if unknown:
    sys.exit("error: no recipe named " + ", ".join(unknown))
seen, todo = set(), list(want)
while todo:
    t = todo.pop()
    if t not in seen and t != "setup":
        seen.add(t); todo += deps.get(t, ())
files = {home.get(t, t) for t in seen} & set(text)
for line in os.environ["PATTERNS"].splitlines():
    group, pattern = line.split("\t")
    hits = sorted(f for f in files if re.search(pattern, text[f]))
    if hits:
        print(group)
        print(f"  {group}: for {', '.join(hits[:6])}{' ...' if len(hits) > 6 else ''}", file=sys.stderr)
PY
}

is_group() { local g; for g in "${GROUPS_ALL[@]}"; do [ "$g" = "$1" ] && return 0; done; return 1; }

order_groups() { # close over NEEDS, keep GROUPS_ALL order
	local want=" base $* " g n
	for g in "${GROUPS_ALL[@]}"; do [[ $want == *" $g "* ]] && for n in ${NEEDS[$g]:-}; do want+="$n "; done; done
	for g in "${GROUPS_ALL[@]}"; do [[ $want == *" $g "* ]] && echo "$g"; done
	return 0
}

write_env() {
	local t p; t=$(theos_dir) p=$(procursus_dir)
	{
		echo "# Written by bin/setup-linux-host.sh. Source it from ~/.profile, ~/.bashrc or ~/.zshrc."
		echo "export PATH=\"$TC/bin:$CCTOOLS/bin:\$HOME/.cargo/bin:\$PATH\""
		[ -d "$t/makefiles" ] && echo "export THEOS=\"$t\""
		[ -f "$p/.xios-sync.json" ] && echo "export XIOS_PROCURSUS=\"$p\""
		true
	} > "$TC/env.sh"
	{
		echo "# Written by bin/setup-linux-host.sh. Source it from ~/.config/fish/config.fish."
		echo "fish_add_path -g --prepend \"$TC/bin\" \"$CCTOOLS/bin\" \"\$HOME/.cargo/bin\""
		[ -d "$t/makefiles" ] && echo "set -gx THEOS \"$t\""
		[ -f "$p/.xios-sync.json" ] && echo "set -gx XIOS_PROCURSUS \"$p\""
		true
	} > "$TC/env.fish"
}

usage() { sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; }

# --- main -------------------------------------------------------------------------------------------
[ "$(uname -s)" = Linux ] || die "this script is for Linux"
CHECK=0 ASSUME_YES=0 NOPKG=0 PKG_LEFT=0
picked=() recipes=()
while [ $# -gt 0 ]; do
	case $1 in
	--check) CHECK=1 ;;
	--yes|-y) ASSUME_YES=1 ;;
	--no-packages) NOPKG=1 ;;
	--for) [ $# -gt 1 ] || die "--for needs recipe names"; IFS=', ' read -ra r <<<"$2"; recipes+=("${r[@]}"); shift ;;
	--list) for g in "${GROUPS_ALL[@]}"; do printf '%-11s %s\n' "$g" "${DESC[$g]}"; done; exit 0 ;;
	-h|--help) usage; exit 0 ;;
	-*) die "unknown option $1 (see --help)" ;;
	all) picked+=("${GROUPS_ALL[@]}") ;;
	*) is_group "$1" || die "no group named $1 (see --list; for a package use --for $1)"; picked+=("$1") ;;
	esac
	shift
done

export PATH="$TC/bin:$HOME/.cargo/bin:$HOME/cctools/bin:$HOME/.local/bin:$PATH"
detect_distro

if [ ${#recipes[@]} -gt 0 ]; then
	have python3 || die "--for needs python3; run this script with 'base' first"
	say "${recipes[*]}:"
	found=$(groups_for "${recipes[@]}")
	# shellcheck disable=SC2206
	picked+=($found base)
fi
if [ ${#picked[@]} = 0 ]; then
	if [ -f "$STATE" ]; then mapfile -t picked < "$STATE"
	elif [ $CHECK = 1 ]; then picked=("${GROUPS_ALL[@]}")
	else usage; exit 2; fi
fi
mapfile -t groups < <(order_groups "${picked[@]}")
say "groups: ${groups[*]} ($DISTRO)"

if [ $CHECK = 1 ]; then
	bad=0
	if [ "$DISTRO" != unknown ]; then
		for g in "${groups[@]}"; do
			mapfile -t miss < <(missing_packages "$g")
			[ ${#miss[@]} = 0 ] || { printf 'MISSING  %-11s packages: %s\n' "$g" "${miss[*]}"; bad=1; }
		done
	fi
	for g in "${groups[@]}"; do for t in ${TOOLS[$g]:-}; do
		if out=$("check_$t" 2>&1); then printf 'ok       %-11s %s\n' "$t" "$out"
		else printf 'MISSING  %-11s %s\n' "$t" "$out"; bad=1; fi
	done; done
	exit $bad
fi

mkdir -p "$TC/bin"
# Before the work, so that a run that stops can be continued without naming the groups again
{ [ -f "$STATE" ] && cat "$STATE"; printf '%s\n' "${groups[@]}"; } | sort -u > "$STATE.new"; mv "$STATE.new" "$STATE"
install_packages "${groups[@]}"
[ $PKG_LEFT = 0 ] || warn "some packages are still missing; a step below may stop because of that"
# Fedora's default fakeroot (the TCP one) always fails in theos's dm.pl; its other one works
[ "$DISTRO" = fedora ] && have fakeroot-sysv && ln -sf "$(command -v fakeroot-sysv)" "$TC/bin/fakeroot"
for g in "${groups[@]}"; do for t in ${TOOLS[$g]:-}; do
	if out=$("check_$t" 2>&1); then say "$t: $out"; continue; fi
	step "installing $t ($out)"
	"install_$t"
	hash -r
	out=$("check_$t" 2>&1) || die "$t still doesn't work: $out"
	say "$t: $out"
done; done
write_env
step "done: ${groups[*]}"
say "Put this in your shell's startup file if it isn't there yet:"
say "  bash, zsh:  . $TC/env.sh"
say "  fish:       source $TC/env.fish"
[ $PKG_LEFT = 0 ] || exit 1
