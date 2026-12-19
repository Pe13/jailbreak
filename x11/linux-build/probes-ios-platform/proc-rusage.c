/* proc-rusage: CPU time and wakeups of a running process over an interval, from
 * proc_pid_rusage(RUSAGE_INFO_V2). `ps -o time` prints 0:00.00 for most processes on
 * iOS 16.6, even as root, so it can't measure idle cost; this can.
 *
 *   proc-rusage PID SECONDS
 *
 * Prints user+system CPU and package-idle / interrupt wakeups over SECONDS.
 * Build: aarch64-apple-darwin-clang -arch arm64 -isysroot <SDK> -miphoneos-version-min=16.0
 *        -O2 proc-rusage.c -o proc-rusage && ldid -S proc-rusage
 * libproc.h is not in the iOS SDK, so proc_pid_rusage is declared here. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <mach/mach_time.h>

#include <sys/resource.h> /* struct rusage_info_v2, RUSAGE_INFO_V2 */
int proc_pid_rusage(int pid, int flavor, void *buffer);

int main(int argc, char **argv)
{
    if (argc != 3) {
        fprintf(stderr, "usage: %s PID SECONDS\n", argv[0]);
        return 2;
    }
    int pid = atoi(argv[1]), secs = atoi(argv[2]);
    struct rusage_info_v2 a, b;
    if (proc_pid_rusage(pid, RUSAGE_INFO_V2, &a) != 0) {
        perror("proc_pid_rusage");
        return 1;
    }
    sleep(secs);
    if (proc_pid_rusage(pid, RUSAGE_INFO_V2, &b) != 0) {
        perror("proc_pid_rusage");
        return 1;
    }
    /* ri_*_time are in mach absolute time units on arm64 (125/3 ns per tick here). */
    mach_timebase_info_data_t tb;
    mach_timebase_info(&tb);
    double cpu_ns = (double)((b.ri_user_time + b.ri_system_time) - (a.ri_user_time + a.ri_system_time))
                    * tb.numer / tb.denom;
    uint64_t idle = b.ri_pkg_idle_wkups - a.ri_pkg_idle_wkups;
    uint64_t intr = b.ri_interrupt_wkups - a.ri_interrupt_wkups;
    printf("pid %d over %d s: cpu %.3f s (%.2f%%), idle wakeups %llu (%.1f/s), interrupt wakeups %llu (%.1f/s)\n",
           pid, secs, cpu_ns / 1e9, cpu_ns / 1e9 / secs * 100, (unsigned long long)idle,
           (double)idle / secs, (unsigned long long)intr, (double)intr / secs);
    return 0;
}
