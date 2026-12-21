/* cpu-cluster.c: which kind of core (performance or efficiency) a process runs on.
 *
 * Runs a fixed integer loop (xorshift, 400 million rounds) and reads its own instruction
 * and cycle counters (proc_pid_rusage, RUSAGE_INFO_V4). The loop is one dependency chain, so
 * it runs at the same instructions per cycle (1.14) on both kinds of core; what tells them
 * apart is the clock its cycles ran at: cycles divided by the CPU time the process got. On the
 * M1 that is about 3.2 GHz on a performance core (Firestorm) and about 2.06 GHz on an
 * efficiency core (Icestorm), the loop taking 0.77 s and 1.19 s. Using CPU time, not wall
 * time, keeps the figure right when the process shares a core with others.
 *
 *   cpu-cluster <tag> [rounds]   one line per round: tag, wall and CPU seconds, GHz, IPC, verdict
 *
 * Build (host): aarch64-apple-darwin-clang -arch arm64 -isysroot <iPhoneOS SDK>
 *   -miphoneos-version-min=16.0 -O2 cpu-cluster.c -o cpu-cluster && ldid -S cpu-cluster
 * Run: from the places to compare; cpu-cluster-contexts.sh does it for launchd jobs, SSH,
 * a desktop session and QoS clamps. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
#include <mach/mach_time.h>

/* RUSAGE_INFO_V4 up to the fields used here (sys/resource.h hides it on iOS). */
struct ri4 {
	uint8_t uuid[16];
	uint64_t user, sys, pkg_idle_wkups, interrupt_wkups, pageins, wired, resident, phys, start, exit;
	uint64_t c_user, c_sys, c_pkg, c_int, c_pageins, c_elapsed, diskr, diskw;
	uint64_t q_def, q_maint, q_bg, q_util, q_legacy, q_ui, q_uiint, billed_sys, serviced_sys;
	uint64_t logical_writes, lifetime_max_phys, instructions, cycles, billed_energy, serviced_energy, interval_max_phys, runnable;
	uint64_t reserved[12];
};
int proc_pid_rusage(int pid, int flavor, void *buffer);

static volatile uint64_t sink;

static void loop(void) {
	uint64_t x = 88172645463325252ull, s = 0;
	for (long i = 0; i < 400000000; i++) {
		x ^= x << 13; x ^= x >> 7; x ^= x << 17;
		s += x & 1023;
	}
	sink = s;
}

int main(int argc, char **argv) {
	const char *tag = argc > 1 ? argv[1] : "-";
	int rounds = argc > 2 ? atoi(argv[2]) : 3;
	for (int r = 0; r < rounds; r++) {
		struct ri4 a = {0}, b = {0};
		struct timespec t0, t1;
		if (proc_pid_rusage(getpid(), 4, &a)) { perror("proc_pid_rusage"); return 1; }
		clock_gettime(CLOCK_MONOTONIC, &t0);
		loop();
		clock_gettime(CLOCK_MONOTONIC, &t1);
		proc_pid_rusage(getpid(), 4, &b);
		double sec = (t1.tv_sec - t0.tv_sec) + (t1.tv_nsec - t0.tv_nsec) / 1e9;
		double ipc = (double)(b.instructions - a.instructions) / (double)(b.cycles - a.cycles);
		/* CPU time: user + system, in Mach absolute time units (24 MHz on Apple silicon). */
		mach_timebase_info_data_t tb; mach_timebase_info(&tb);
		double cpu = (double)((b.user + b.sys) - (a.user + a.sys)) * tb.numer / tb.denom / 1e9;
		double ghz = (double)(b.cycles - a.cycles) / cpu / 1e9;
		printf("%-28s wall %.3f s  cpu %.3f s  %.2f GHz  IPC %.2f  %s\n", tag, sec, cpu, ghz, ipc,
		       ghz > 2.7 ? "performance" : ghz < 2.3 ? "efficiency" : "mixed");
		fflush(stdout);
	}
	return 0;
}
