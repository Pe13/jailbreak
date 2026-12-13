// std::chrono time zones with Xios's libc++experimental (-fexperimental-library):
// database version and size, current zone, a lookup with DST, conversions both ways,
// leap seconds, and errors. Build for iOS 16.3+ (std::format of floating point). Expected on an iPad in Europe/Rome: version = the
// system's (/usr/share/zoneinfo/+VERSION), zone Europe/Rome, leap seconds 27.
#include <chrono>
#include <cstdio>
#include <format>
#include <iostream>

int main() {
  using namespace std::chrono;
  const tzdb& db = get_tzdb();
  std::cout << "version " << db.version << ", " << db.zones.size() << " zones, " << db.links.size()
            << " links, " << db.leap_seconds.size() << " leap seconds\n";
  if (!db.leap_seconds.empty())
    std::cout << "first leap second " << db.leap_seconds.front().date() << " (" << db.leap_seconds.front().value()
              << "), last " << db.leap_seconds.back().date() << "\n";

  const time_zone* here = current_zone();
  std::cout << "current zone " << here->name() << "\n";

  auto t = sys_days{2026y / July / 1} + 12h;
  zoned_time ny{"America/New_York", t};
  zoned_time rome{"Europe/Rome", t};
  std::cout << std::format("2026-07-01 12:00 UTC = {} = {}\n", ny, rome);
  std::cout << std::format("winter: {}\n", zoned_time{"America/New_York", sys_days{2026y / January / 1} + 12h});
  std::cout << "link US/Eastern -> " << locate_zone("US/Eastern")->name() << "\n";

  auto now = zoned_time{here, system_clock::now()};
  std::cout << std::format("now here: {:%F %T %Z}\n", now);
  auto utc = utc_clock::from_sys(sys_days{2017y / January / 1});
  std::cout << "utc_clock leap seconds before 2017: " << get_leap_second_info(utc).elapsed << "\n";

  try { (void)locate_zone("Nowhere/Atlantis"); } catch (const std::runtime_error& e) { std::cout << "missing zone: " << e.what() << "\n"; }
  try {
    (void)zoned_time{"Europe/Rome", local_days{2026y / March / 29} + 2h + 30min};
  } catch (const nonexistent_local_time& e) { std::cout << "nonexistent_local_time ok\n"; }
  std::cout << "remote_version " << remote_version() << "\n";
}
