#!/usr/bin/env bash
# Install the libc++ headers WebKitGTK 2.54 compiles against, plus the C++ compiler wrapper
# that selects them. Plan and evidence: docs/webkitgtk-toolchain-plan.md section 15.
#
# Why: the iOS 16.5 SDK ships libc++ 15, which has no <expected>, and WTF includes it
# unconditionally. We compile with newer headers but still link the SYSTEM libc++.1.dylib, so
# no libc++ is shipped. Vendor availability annotations stay ON, so anything that needs a newer
# runtime than the deployment target is a compile error rather than a load failure on device.
#
# These stay private to this directory on purpose. Installing the host's libc++ package would put
# /usr/include/c++/v1 on the search path of every cross-compile on the machine.
#
# Usage: setup-webkit-libcxx.sh <llvm-project-src.tar.xz> <sha256> <dest-dir> <real-c++-compiler>
set -euo pipefail

tarball=$1 sha256=$2 dest=$3 real_cxx=$4

echo "$sha256  $tarball" | sha256sum -c -

rm -rf "$dest"
mkdir -p "$dest/v1" "$dest/bin" "$dest/src"
tar -C "$dest/src" -xf "$tarball" --strip-components=1 --wildcards \
	'*/libcxx/include/*' '*/libcxx/vendor/llvm/default_assertion_handler.in' \
	'*/libcxxabi/include/*'
cp -a "$dest/src/libcxx/include/." "$dest/v1/"
# -nostdinc++ also hides the SDK's cxxabi.h, so these come from the same release.
cp -a "$dest/src/libcxxabi/include/." "$dest/v1/"
cp "$dest/src/libcxx/vendor/llvm/default_assertion_handler.in" "$dest/v1/__assertion_handler"
rm -rf "$dest/src"
find "$dest/v1" \( -name '*.in' -o -name CMakeLists.txt \) -delete

# The ABI matches the system dylib (v1, __1). Mode 2 is hardening off, as in the system build.
# There is no time zone database on iOS 16, and PSTL stays on the serial backend.
cat > "$dest/v1/__config_site" <<'EOF'
#ifndef _LIBCPP___CONFIG_SITE
#define _LIBCPP___CONFIG_SITE

#define _LIBCPP_ABI_VERSION 1
#define _LIBCPP_ABI_NAMESPACE __1
#define _LIBCPP_ABI_FORCE_ITANIUM 0
#define _LIBCPP_ABI_FORCE_MICROSOFT 0
#define _LIBCPP_HAS_THREADS 1
#define _LIBCPP_HAS_MONOTONIC_CLOCK 1
#define _LIBCPP_HAS_MUSL_LIBC 0
#define _LIBCPP_HAS_THREAD_API_PTHREAD 1
#define _LIBCPP_HAS_THREAD_API_EXTERNAL 0
#define _LIBCPP_HAS_THREAD_API_WIN32 0
#define _LIBCPP_HAS_THREAD_API_C11 0
#define _LIBCPP_HAS_VENDOR_AVAILABILITY_ANNOTATIONS 1
#define _LIBCPP_HAS_FILESYSTEM 1
#define _LIBCPP_HAS_RANDOM_DEVICE 1
#define _LIBCPP_HAS_LOCALIZATION 1
#define _LIBCPP_HAS_UNICODE 1
#define _LIBCPP_HAS_WIDE_CHARACTERS 1
#define _LIBCPP_HAS_TIME_ZONE_DATABASE 0
#define _LIBCPP_INSTRUMENTED_WITH_ASAN 0
#define _LIBCPP_PSTL_BACKEND_SERIAL
#define _LIBCPP_HARDENING_MODE_DEFAULT 2
#define _LIBCPP_ASSERTION_SEMANTIC_DEFAULT 2
#define _LIBCPP_LIBC_PICOLIBC 0
#define _LIBCPP_LIBC_NEWLIB 0
#define _LIBCPP_LIBC_LLVM_LIBC 0

#endif // _LIBCPP___CONFIG_SITE
EOF

# Procursus's CXXFLAGS add -isystem for the SDK's libc++ 15 headers. Left in, they would win the
# include order over the new headers and the two versions would mix, so the wrapper drops them.
cat > "$dest/bin/cxx" <<EOF
#!/usr/bin/env bash
args=()
while [ \$# -gt 0 ]; do
  case "\$1" in
    -isystem)
      case "\$2" in */c++/v1) ;; *) args+=("\$1" "\$2") ;; esac
      shift 2; continue ;;
    -isystem*/c++/v1) shift; continue ;;
  esac
  args+=("\$1"); shift
done
exec $real_cxx -nostdinc++ -isystem "$dest/v1" "\${args[@]}"
EOF
chmod +x "$dest/bin/cxx"

touch "$dest/.complete"
