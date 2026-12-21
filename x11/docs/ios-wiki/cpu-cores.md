# Performance and efficiency cores

Which CPU cores a process gets on Apple silicon, and why everything a jailbreak daemon starts
runs on the slow ones.

**Short version:**
- launchd starts every daemon in "efficient" mode unless Apple's own database
  (`com.apple.jetsamproperties.<board>.plist`) gives its **label** `EnergyEfficiencyMode =
  UserInterface`. In efficient mode the daemon and **every process below it** run only on the
  efficiency cores, even 8 busy processes on an 8-core M1.
- Keys in a LaunchDaemons plist don't change it (`ProcessType`, `POSIXSpawnType`,
  `EnergyEfficiencyMode`, `JetsamProperties`), and a process can't leave it: only launchd may
  create the process groups (coalitions) that carry the mode. A job **submitted** to launchd
  (`SMJobSubmit`) can borrow another label's entry with `_JetsamPropertiesIdentifier`; that is
  how `ioscd` gets the performance cores since xios-launcher-tools 0.1.15-15.
- iGhostVT's shells (started by `ighostvtd`) are in that mode, as our desktops were; SSH
  sessions are not, because Apple's database lists `com.openssh.sshd`. A compile takes about
  2.5 to 3.5 times as long there as over SSH.
- Only "background" (Darwin background, 0.6 GHz) can be put on a running process; the
  efficiency cores at full clock (a utility QoS clamp) only when it starts.
- Processes started by an app get the performance cores, also while the app is in the
  background, but iOS kills them when the app ends.

## A daemon's whole process tree runs on the efficiency cores

- **You see:** a program is much slower in a desktop terminal (alacritty, konsole) or in
  iGhostVT than over SSH: `clang++ -std=c++20 1.cpp` takes 3.4 s instead of 0.9 s, and `time`
  shows the extra time as **user** time, not waiting. Priority, QoS, environment, `ulimit` and
  jetsam band are the same in both places. Running more jobs in parallel doesn't help as it
  should (`make -j8`: 8 jobs take twice as long as 4).
- **Fact:** launchd creates a coalition for each job it starts. Unless the job's label has
  `EnergyEfficiencyMode = UserInterface` in `/System/Library/LaunchDaemons/com.apple.jetsamproperties.J408.plist`,
  it creates it as efficient; XNU then gives the coalition's thread group
  `THREAD_GROUP_FLAGS_EFFICIENT`, and the performance controller keeps the group on the
  efficiency cores, at 2.06 GHz instead of 3.2 GHz on the M1. Children stay in the coalition, so
  the mode covers everything the daemon starts. 8 processes at once stay on the 4 efficiency
  cores and share them; they never spill to the idle performance cores.
- The database lists 50 Apple daemons as `UserInterface`, among them `com.openssh.sshd`,
  `com.openssh.sshd2`, `com.dropbear.sshd` and `com.dropbear.sshd2`; no other process kind
  (App, SystemApp, XPCService, ...) has the key. `com.max.ioscd` and `wiki.qaq.ighostvtd`
  have no entry.
- It goes by label only: the plist that runs at 2.06 GHz under a test label runs at 3.2 GHz
  under `com.dropbear.sshd2`, and an exact copy of `sshd`'s plist under another label is slow.
  launchd ignores `EnergyEfficiencyMode` and `JetsamPriority` in a job's own plist.
- A QoS clamp is a separate, additional limit: `taskpolicy -c utility` moves an SSH process to
  the efficiency cores (2.06 GHz), `-c background` also lowers their clock (0.66 GHz).
- **Source:** device, iPad13,16 (M1), iOS 16.6, Dopamine, 2026-12-21:
  `probes-ios-platform/cpu-cluster.c` and `cpu-cluster-contexts.sh`
  (`cpu-cluster-results-2026-12-21.txt`: SSH, QoS clamps, launchd jobs with and without the
  plist keys, the borrowed label, 8 at once from each, a process spawned by niri);
  `jetsamproperties-modes.py` (`jetsamproperties-modes-results-2026-12-21.txt`). Kernel side:
  XNU `osfmk/kern/coalition.c` (the `efficient` bit, "launchd has marked the coalition as
  efficient", and `thread_group_create_and_retain(efficient ? THREAD_GROUP_FLAGS_EFFICIENT : ...)`
  in `i_coal_jetsam_init`) and `bsd/kern/sys_coalition.c` (`coalition()` refuses callers outside
  a privileged coalition with EPERM; `COALITION_INFO_SET_EFFICIENCY` returns ENOTSUP: "this flag
  must be set during create"), current main branch of apple-oss-distributions/xnu, not the
  exact iOS 16.6 kernel. Root calling `coalition_create` on the iPad: EPERM, also with
  `com.apple.private.coalition-policy`, `-spawn` and `-info` entitlements (2026-12-21, not kept
  as a probe).
- **In code:** don't chase a slow build in a desktop session with compiler flags; check the
  clock with `cpu-cluster` first. A daemon that needs the performance cores must be submitted
  with `_JetsamPropertiesIdentifier` (next section). Measure performance over SSH, or say where a figure was
  taken. **Unverified:** that the efficient mode also affects the desktop compositors and apps
  noticeably (iosc, KWin, Krita); their frame times were never compared against an SSH-started
  copy.

## Processes started by an app get the performance cores until the app ends

- **Fact:** a process started with `posix_spawn` by the Xios app (in front) ran on the
  performance cores: clang at IPC 2.4, as over SSH. It stayed there for the 40 s measured after
  the app went to the background. The app itself, in the background, is suspended and runs
  nothing (a library loaded into it with `opainject` never started). When the app process was
  killed, iOS ended its child too.
- **Source:** device, as above, 2026-12-21: `probes-ios-platform/app-child-cluster.c`,
  `app-child-cluster.sh`, `app-child-cluster-run.sh` (`app-child-cluster-results-2026-12-21.txt`;
  the runs used earlier forms of those files, described there). **Unverified:** whether iOS
  takes the performance cores away from an app's children after longer than 40 s in the
  background, and whether the children die when the app is closed by the user or by jetsam
  rather than by `kill` (likely the same: the whole app coalition ends).
- **In code:** an app can't host long-lived desktop processes: they would die with it.

## A submitted job can borrow another label's energy mode

- **Fact:** launchd honours `_JetsamPropertiesIdentifier = <label>` in a job submitted with
  `SMJobSubmit` (ServiceManagement, a private framework on iOS, `kSMDomainSystemLaunchd`): the
  job gets that label's entry of the jetsam properties, energy mode included. A test job
  submitted with `com.openssh.sshd` ran at 3.17 GHz in band 180; without the key, 2.06 GHz in
  band 40. The same key in a plist loaded from LaunchDaemons is ignored (launchd's own string:
  "Ignoring _JetsamPropertiesIdentifier on a service which isn't submitted"). launchd still
  creates the coalition under the job's own label. Submitted jobs show up in `user/501`
  (`launchctl print system/<label>` still finds them, with a warning), run as root unless
  `UserName` says otherwise, honour `KeepAlive` (restarted after the 10 s throttle), and are
  gone after a reboot, so something must submit them at every boot.
- Memory limits come from the entry too, for the job's own process only: its children keep the
  default (5120 MB), as sshd's children do under its 15 MB entry. `com.dropbear.sshd` sets no
  limit, and `ioscd` submitted with it kept the 18 MB it had as a LaunchDaemon.
- **Source:** device, as above, 2026-12-21: `probes-ios-platform/launchd-submit-jpi.c`,
  `launchd-submit-jpi.sh` (`launchd-submit-jpi-results-2026-12-21.txt`). The memory limits
  were read with `memorystatus_control(MEMORYSTATUS_CMD_GET_MEMLIMIT_PROPERTIES)` (not kept as
  a probe).
- **In code:** `apps/iosc-desktop/src/xios-launchd-submit.c` submits a job plist;
  `com.max.ioscd-submit.plist` runs it at boot for `ioscd`
  (`/var/jb/usr/share/xios/launchd/com.max.ioscd.plist`, which borrows `com.dropbear.sshd`).

## Only background can be put on a running process

- **Fact:** `setpriority(PRIO_DARWIN_PROCESS, pid, PRIO_DARWIN_BG)` from root moves a running
  process to the efficiency cores at their lowest clock (3.20 to about 0.62 GHz within a
  second), and processes it starts afterwards inherit it. Nothing gives a running process the
  efficiency cores at full clock: `PRIO_DARWIN_ROLE` is not supported, and the Mach task role,
  per-thread QoS and base QoS policies (`task_policy_set`, `thread_policy_set`, through
  `task_for_pid`) are refused or have no effect. A utility QoS clamp given when a program
  starts (`taskpolicy -c utility`, `posix_spawnattr_set_qos_clamp_np`) does: 2.06 GHz,
  inherited by every descendant.
- **Source:** device, as above, 2026-12-21: `probes-ios-platform/running-process-class.c`
  (`running-process-class-results-2026-12-21.txt`, with the inheritance checks).
- **In code:** `/var/jb/etc/xios/core-policy` lists programs to keep off the performance
  cores: `efficient` is applied by `ioscd` when it starts an app or session
  (`apps/iosc-desktop/src/xios-core-policy.h`), `background` by `xios-core-policyd` to any
  matching process.

## Busy work pulls its whole coalition onto the performance cores

- **Fact:** outside the efficient mode, a thread that does light periodic work (1 ms every
  16 ms) runs on the efficiency cores (93 to 96% of samples), and a busy thread on the
  performance cores from its first sample. But the choice is made for a whole thread group,
  and a launchd job's coalition is one: while any process of the coalition is busy, light
  threads in it run on the performance cores too (100%), in the same process or in another
  one. Over SSH that is the SSH session; under `ioscd` it is every desktop session and app
  it started. A busy process under a background clamp doesn't pull the others: a light
  process beside it stayed on the efficiency cores (96%).
- **Source:** device, as above, 2026-12-21: `probes-ios-platform/busy-vs-light.c`
  (`busy-vs-light-results-2026-12-21.txt`), over SSH and launched by `ioscd`.
- **In code:** an idle desktop costs no performance-core time, but during a compile the
  compositor and every app run on the performance cores as well. A long job that nobody
  waits for should get `taskpolicy -c background` or a `core-policy` entry, which keeps both
  it and the rest of the desktop off them.
