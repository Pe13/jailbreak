/* app-child-cluster.c: do processes started by an app get performance cores, and what happens
 * to them when the app goes to the background or ends?
 *
 * A dylib loaded into a running app with Dopamine's opainject. Its constructor starts
 * app-child-cluster.sh as a child of the app (posix_spawn) and returns. The script runs
 * cpu-cluster in a loop (and, in the first run, a clang compile under runprobe; see the
 * results file), and app-child-cluster-run.sh moves the app to the background and kills it
 * while that goes on.
 *
 * Build on the iPad: clang -O2 -dynamiclib app-child-cluster.c -o acc.dylib && ldid -S acc.dylib
 * opainject loads a path once per process: copy the dylib under a new name for a second run. */
#include <spawn.h>
#include <stdio.h>
#include <pthread.h>

static void *run(void *u) {
	(void)u;
	char *argv[] = {"/var/jb/bin/bash", "/var/jb/var/mobile/tmp/acc/app-child-cluster.sh", NULL};
	char *envp[] = {"PATH=/var/jb/usr/local/bin:/var/jb/usr/bin:/var/jb/bin:/usr/bin:/bin",
	                "HOME=/var/jb/var/mobile", NULL};
	pid_t pid;
	int e = posix_spawn(&pid, argv[0], NULL, NULL, argv, envp);
	FILE *f = fopen("/var/jb/var/mobile/tmp/acc/spawn.txt", "w");
	if (f) { fprintf(f, "posix_spawn from the app: %d, child %d\n", e, e ? -1 : pid); fclose(f); }
	return NULL;
}

__attribute__((constructor)) static void init(void) {
	pthread_t t;
	pthread_create(&t, NULL, run, NULL);
	pthread_detach(t);
}
