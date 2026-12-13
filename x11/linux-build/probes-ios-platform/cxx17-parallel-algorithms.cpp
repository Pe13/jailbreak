// Probe: C++17 parallel algorithms (std::execution) on iOS with the SDK libc++.
// Build: ios-clang++ -std=c++20 -O2 -fexperimental-library cxx17-parallel-algorithms.cpp (or clang++-21 on the iPad).
// Without -fexperimental-library, <execution> declares no policies. Result 2026-12-13, iPad13,16, iOS 16.6:
// sort 50M doubles seq 2818 ms / par 1278 ms; reduce 47 / 17 ms; transform 225 / 68 ms (par_unseq); 8 threads; results equal.
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <execution>
#include <numeric>
#include <random>
#include <thread>
#include <vector>
#include <mutex>
#include <set>
template <class F> static double ms(F f) {
	auto t = std::chrono::steady_clock::now(); f();
	return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t).count();
}
int main() {
	const size_t n = 50'000'000;
	std::vector<double> a(n);
	std::mt19937_64 rng(1);
	std::uniform_real_distribution<double> d(0, 1);
	for (auto &x : a) x = d(rng);
	auto b = a, c = a;
	double s1 = 0, s2 = 0;
	printf("sort     seq %7.1f ms  par %7.1f ms\n",
	       ms([&] { std::sort(std::execution::seq, b.begin(), b.end()); }),
	       ms([&] { std::sort(std::execution::par, c.begin(), c.end()); }));
	printf("  same result: %s\n", b == c ? "yes" : "NO");
	printf("reduce   seq %7.1f ms  par %7.1f ms\n",
	       ms([&] { s1 = std::reduce(std::execution::seq, a.begin(), a.end()); }),
	       ms([&] { s2 = std::reduce(std::execution::par, a.begin(), a.end()); }));
	printf("  sums: %.6f %.6f\n", s1, s2);
	std::vector<double> o1(n), o2(n);
	printf("transform seq %7.1f ms  par %7.1f ms\n",
	       ms([&] { std::transform(std::execution::seq, a.begin(), a.end(), o1.begin(), [](double x) { return std::sqrt(x) * std::sin(x); }); }),
	       ms([&] { std::transform(std::execution::par_unseq, a.begin(), a.end(), o2.begin(), [](double x) { return std::sqrt(x) * std::sin(x); }); }));
	printf("  same result: %s\n", o1 == o2 ? "yes" : "NO");
	std::mutex m; std::set<std::thread::id> ids;
	std::for_each(std::execution::par, a.begin(), a.begin() + 1'000'000, [&](double) { std::lock_guard l(m); ids.insert(std::this_thread::get_id()); });
	printf("threads used by for_each(par): %zu (hardware_concurrency %u)\n", ids.size(), std::thread::hardware_concurrency());
}
