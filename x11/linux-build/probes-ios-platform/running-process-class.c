/* running-process-class.c: which scheduling classes can be put on a process that is already
 * running. Root; task_for_pid needs the entitlements in the build line.
 *   running-process-class <pid> darwin-bg                 setpriority(PRIO_DARWIN_PROCESS, BG)
 *   running-process-class <pid> prio-role <n>             setpriority(PRIO_DARWIN_ROLE, n)
 *   running-process-class <pid> role <n>                  task_policy_set TASK_CATEGORY_POLICY
 *   running-process-class <pid> thread-qos <tier>         thread_policy_set THREAD_QOS_POLICY, every thread
 *   running-process-class <pid> base-qos <lat> <thr>      task_policy_set TASK_BASE_QOS_POLICY
 * Run cpu-cluster <tag> 8 in the background, apply one after 1.7 s, read the per-round GHz.
 * Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -O2
 *   running-process-class.c -o running-process-class && ldid -S<ent.xml> running-process-class,
 *   ent.xml: task_for_pid-allow, com.apple.system-task-ports, platform-application. */
#include <mach/mach.h>
#include <mach/task_policy.h>
#include <mach/thread_policy.h>
#include <stdio.h>
#define THREAD_QOS_POLICY 9
struct thread_qos_policy { integer_t qos_tier; integer_t tier_importance; };
#define THREAD_QOS_POLICY_COUNT 2
#include <stdlib.h>
#include <sys/resource.h>
#include <string.h>
int main(int c, char **v) {
	if (!strcmp(v[2], "darwin-bg") || !strcmp(v[2], "prio-role")) { int r = !strcmp(v[2], "darwin-bg") ? setpriority(4, atoi(v[1]), 0x1000) : setpriority(6, atoi(v[1]), atoi(v[3])); if (r) perror("setpriority"); return r != 0; }
	task_t t; kern_return_t kr = task_for_pid(mach_task_self(), atoi(v[1]), &t);
	if (kr) { printf("task_for_pid: %s\n", mach_error_string(kr)); return 1; }
	if (!strcmp(v[2], "role")) { struct task_category_policy p = { atoi(v[3]) };
		kr = task_policy_set(t, TASK_CATEGORY_POLICY, (task_policy_t)&p, TASK_CATEGORY_POLICY_COUNT); }
	else if (!strcmp(v[2], "base-qos")) { struct task_qos_policy p = { atoi(v[3]), atoi(v[4]) };
		kr = task_policy_set(t, TASK_BASE_QOS_POLICY, (task_policy_t)&p, TASK_QOS_POLICY_COUNT); }
	else { thread_act_array_t th; mach_msg_type_number_t n; task_threads(t, &th, &n);
		for (unsigned i = 0; i < n; i++) { struct thread_qos_policy p = { atoi(v[3]), 0 };
			kern_return_t k = thread_policy_set(th[i], THREAD_QOS_POLICY, (thread_policy_t)&p, THREAD_QOS_POLICY_COUNT); if (k) kr = k; } }
	if (kr) printf("%s: %s\n", v[2], mach_error_string(kr));
	return kr != 0;
}
