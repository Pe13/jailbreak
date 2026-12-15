#import "KRRoot.h"
#import "KRConfig.h"
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>

/* Private (spawn_private.h); the calls TrollStore apps and jailbreak apps use for root helpers. */
extern int posix_spawnattr_set_persona_np(const posix_spawnattr_t *, uid_t, uint32_t);
extern int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t *, uid_t);
extern int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t *, uid_t);
#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1

BOOL KRHelperInstalled(void)
{
    return [NSFileManager.defaultManager fileExistsAtPath:@KR_HELPER_PLIST];
}

int KRRunHelperAsRoot(NSArray<NSString *> *args, NSString **output)
{
    NSString *helper = @KR_HELPER_PATH;
    if (![NSFileManager.defaultManager isExecutableFileAtPath:helper]) {
        if (output) *output = @"keyremapd is missing: reinstall com.pe13.keyremap";
        return -1;
    }
    NSMutableArray *all = [NSMutableArray arrayWithObject:helper];
    [all addObjectsFromArray:args];
    char *argv[all.count + 1];
    for (NSUInteger i = 0; i < all.count; i++) argv[i] = (char *)[all[i] UTF8String];
    argv[all.count] = NULL;

    int err[2];
    if (pipe(err) != 0) return -1;
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_adddup2(&fa, err[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&fa, err[0]);
    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);
    pid_t pid;
    int rc = posix_spawn(&pid, argv[0], &fa, &attr, argv, NULL);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&fa);
    close(err[1]);
    if (rc != 0) {
        close(err[0]);
        if (output) *output = [NSString stringWithFormat:@"spawn failed: %s", strerror(rc)];
        return -1;
    }
    NSMutableData *data = [NSMutableData data];
    char buf[512];
    ssize_t n;
    while ((n = read(err[0], buf, sizeof buf)) > 0) [data appendBytes:buf length:(NSUInteger)n];
    close(err[0]);
    int status = 0;
    waitpid(pid, &status, 0);
    if (output) *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}
