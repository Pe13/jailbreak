// cxx-header-features: do C++20/23 library features that libc++ 22 headers (Xcode 27.2 SDK)
// provide actually run on iOS 16.6's libc++.1.dylib (libc++ 15 runtime)?
// One case per argv[1], so a load-time failure of one (missing symbol) doesn't hide the rest:
//   contains fold_left keys svcmp mkunique fmt_int fmt_double fmt_prec pmr_vector pmr_mono
//   pmr_default expected expected_throw to_chars_d print
// Add -DNO_EXPECTED to leave out <expected> (with availability off it needs the
// bad_expected_access<void> vtable, which iOS 16.6 lacks).
// Add -DNO_PRINT to leave out <print> (with availability off it needs __is_posix_terminal).
// Add -DNO_PMR to leave out the pmr cases (a binary that references std::pmr symbols
// cannot load at all on iOS 16.6, so it must be a separate binary).
// Build (host), variants, SDK = .../iPhoneOS27.2.sdk:
//   A: -miphoneos-version-min=16.4                                  (honest: no SDK lie needed)
//   B: -miphoneos-version-min=16.0 -D_LIBCPP_DISABLE_AVAILABILITY   (turns availability off)
//   -std=c++23 -isysroot $SDK ; then `ldid -S`
// Run as mobile from /var/jb/var/mobile/tmp/cxx:  ./cxxfeat-B pmr_mono   (exit 0 and "ok" = works)
#include <algorithm>
#include <ranges>
#include <map>
#include <vector>
#include <string>
#include <string_view>
#include <memory>
#include <format>
#ifndef NO_PMR
#include <memory_resource>
#endif
#ifndef NO_EXPECTED
#include <expected>
#endif
#include <charconv>
#include <compare>
#include <cstdio>
#include <cstring>
#ifndef NO_PRINT
#include <print>
#endif
#include <functional>

static int fail(const char *w) { printf("FAIL %s\n", w); return 1; }
int main(int argc, char **argv) {
  const char *c = argc > 1 ? argv[1] : "";
  auto is = [&](const char *n) { return !strcmp(c, n); };
  if (is("contains")) { std::vector<int> v{1, 2, 3}; if (!std::ranges::contains(v, 2) || std::ranges::contains(v, 9)) return fail(c); }
  else if (is("fold_left")) { std::vector<int> v{1, 2, 3}; if (std::ranges::fold_left(v, 0, std::plus<>()) != 6) return fail(c); }
  else if (is("keys")) { std::map<int, int> m{{1, 2}, {3, 4}}; int s = 0; for (auto k : m | std::views::keys) s += k; if (s != 4) return fail(c); }
  else if (is("svcmp")) { std::string_view a = "a", b = "b"; if (!((a <=> b) < 0) || (a <=> a) != 0) return fail(c); }
  else if (is("mkunique")) { auto p = std::make_unique_for_overwrite<int[]>(4); p[0] = 7; if (p[0] != 7) return fail(c); }
  else if (is("fmt_int")) { auto s = std::format("{} {:05d} {:x}", 42, 7, 255); printf("'%s'\n", s.c_str()); if (s != "42 00007 ff") return fail(c); }
  else if (is("fmt_double")) { auto s = std::format("{} {}", 1.5, 0.1); printf("'%s'\n", s.c_str()); if (s != "1.5 0.1") return fail(c); }
  else if (is("fmt_prec")) { auto s = std::format("{:.2f} {:e} {:>8.1f}", 3.14159, 12345.678, 2.55); printf("'%s'\n", s.c_str()); if (s != "3.14 1.234568e+04      2.5" && s != "3.14 1.234568e+04      2.6") return fail(c); }
#ifndef NO_PMR
  else if (is("pmr_vector")) { std::pmr::vector<int> v; for (int i = 0; i < 100; i++) v.push_back(i); if (v.size() != 100) return fail(c); }
#endif
#ifndef NO_PMR
  else if (is("pmr_mono")) { char b[256]; std::pmr::monotonic_buffer_resource r(b, sizeof b); std::pmr::vector<int> v(&r); for (int i = 0; i < 1000; i++) v.push_back(i); if (v[999] != 999) return fail(c); }
#endif
#ifndef NO_PMR
  else if (is("pmr_default")) { auto *r = std::pmr::get_default_resource(); void *p = r->allocate(64, 16); if (!p) return fail(c); r->deallocate(p, 64, 16); }
#endif
#ifndef NO_EXPECTED
  else if (is("expected")) { std::expected<int, int> e = std::unexpected(3); std::expected<int, int> g = 5; if (e.error() != 3 || *g != 5) return fail(c); }
#endif
#ifndef NO_EXPECTED
  else if (is("expected_throw")) { std::expected<int, int> e = std::unexpected(3); try { (void)e.value(); } catch (const std::bad_expected_access<int> &x) { printf("caught, error=%d\n", x.error()); puts("ok"); return 0; } return fail(c); }
#endif
  else if (is("to_chars_d")) { char b[64]; auto r = std::to_chars(b, b + 64, 2.5); printf("'%.*s'\n", (int)(r.ptr - b), b); if (strncmp(b, "2.5", 3)) return fail(c); }
#ifndef NO_PRINT
  else if (is("print")) { std::print("hi {} {}\n", 1, 2.5); }
#endif
  else { printf("unknown case\n"); return 2; }
  puts("ok");
  return 0;
}
