#!/usr/bin/env bash
# cxx-build-probe: compile-only test of C++20/23 library features against an SDK's libc++
# headers, with -miphoneos-version-min=16.0 or 16.4. Records which lines fail and why
# (availability error vs missing). Usage: cxx-build-probe.sh <sdk> <min-version> [-std flag]
#   cxx-build-probe.sh /home/pi/xios-toolchains/swift-6.4.3/sdk/iPhoneOS27.2.sdk 16.0 c++23
#   cxx-build-probe.sh /home/pi/cctools/SDK/iPhoneOS.sdk 16.0 c++2b
# No run step: nothing here is executed. (Runtime: cxx-header-features.cpp, cxx-runtime-symbols.cpp.)
set -u
sdk=$1 ver=$2 std=${3:-c++23}
CXX=/home/pi/cctools/bin/aarch64-apple-darwin-clang++
d=$(mktemp -d)
hdr='#include <algorithm>
#include <ranges>
#include <map>
#include <vector>
#include <string>
#include <string_view>
#include <memory>
#if __has_include(<format>)
#include <format>
#endif
#if __has_include(<memory_resource>)
#include <memory_resource>
#endif
#if __has_include(<expected>)
#include <expected>
#endif
#include <charconv>
#include <compare>
'
w() { printf '%s\nint main(){ %s }\n' "$hdr" "$2" > "$d/$1.cpp"; }
w contains        'std::vector<int> v{1,2,3}; return std::ranges::contains(v,2)?0:1;'
w fold_left       'std::vector<int> v{1,2,3}; return std::ranges::fold_left(v,0,std::plus<>())==6?0:1;'
w views_keys      'std::map<int,int> m{{1,2}}; int s=0; for(auto k: m|std::views::keys) s+=k; return s;'
w sv_spaceship    'std::string_view a="a",b="b"; return (a<=>b)<0?0:1;'
w make_unique_for_overwrite 'auto p=std::make_unique_for_overwrite<int[]>(4); return p[0]*0;'
w format_int      'auto s=std::format("{} {:05d}",42,7); return s.size();'
w format_double   'auto s=std::format("{}",1.5); return s.size();'
w pmr_vector      'std::pmr::vector<int> v; v.push_back(1); return v.size();'
w pmr_monotonic   'char b[256]; std::pmr::monotonic_buffer_resource r(b,sizeof b); std::pmr::vector<int> v(&r); v.push_back(1); return 0;'
w expected        'std::expected<int,int> e=std::unexpected(3); return e.error();'
w expected_throw  'std::expected<int,int> e=std::unexpected(3); try{(void)e.value();}catch(const std::bad_expected_access<int>&){return 0;} return 1;'
w to_chars_double 'char b[64]; auto r=std::to_chars(b,b+64,1.5); return (int)(r.ptr-b);'
for f in "$d"/*.cpp; do
  n=$(basename "$f" .cpp)
  out=$($CXX -arch arm64 -miphoneos-version-min="$ver" -isysroot "$sdk" -std="$std" -c "$f" -o /dev/null 2>&1); rc=$?
  echo "$n rc=$rc $(echo "$out" | grep -m1 'error' | sed 's|.*/c++/v1/||' | cut -c1-200)"
done
rm -rf "$d"
