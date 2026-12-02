# Signals and Mach exceptions

How a process can catch its own faults and traps: what WebAssembly engines (bounds checks via
guard pages, trap instructions), garbage collectors and emulators rely on.

**Short version:** both routes work on iOS 16.6 under Dopamine. POSIX signals: install
handlers for **SIGBUS** (page faults land there, not in SIGSEGV), SIGSEGV, SIGILL and SIGTRAP,
and read or move the PC through `uc_mcontext->__ss`. Mach exception ports: a process may set
its own and receive its faults as Mach messages. A report that this gets the process killed
with EXC_GUARD comes from an A10 on iPadOS 17.6.1 and doesn't hold here.

## POSIX signals work

- **Fact:** handlers installed with `sigaction` (`SA_SIGINFO | SA_NODEFER | SA_ONSTACK`, on an
  alternate stack, as Firefox installs them) get the fault, and moving the PC in the
  `ucontext` past the faulting instruction resumes the program:

  | Fault | Signal | Resumed |
  |---|---|---|
  | load from a `PROT_NONE` page | **SIGBUS** (not SIGSEGV as on Linux), `si_addr` = the page | yes |
  | `brk #imm` | SIGTRAP | yes |
  | `udf` (permanently undefined) | SIGILL | yes |

  On arm64 Darwin the registers are in `ucontext_t->uc_mcontext->__ss` (`__pc`, `__fp`,
  `__sp`, `__lr`, `__x[]`).
- **Source:** `x11/linux-build/probes-ios-platform/sigtrap.c`, `sigtrap-results-2026-12-01.txt`.
- **In code:** code ported from Linux that installs SIGSEGV only (or SIGBUS only on 32-bit
  ARM, like SpiderMonkey's wasm handler) misses page faults here: install SIGBUS too.

## A process may set its own Mach exception ports

- **You see:** nothing goes wrong: `task_set_exception_ports`, `thread_set_exception_ports`
  and `thread_swap_exception_ports` return `KERN_SUCCESS` and the process keeps running.
- **Fact:** in a process of its own (a platform binary under Dopamine), all of these succeed
  and the process survives: task and thread ports; masks `EXC_MASK_BAD_ACCESS`,
  `BAD_ACCESS|BAD_INSTRUCTION`, `BREAKPOINT`, `ALL`; a null port; behaviours
  `EXCEPTION_DEFAULT` and `EXCEPTION_STATE_IDENTITY|MACH_EXCEPTION_CODES` with
  `ARM_THREAD_STATE64`. A fault on a `PROT_NONE` page reaches a handler thread receiving on
  the port as `mach_exception_raise` (msgh_id 2405). Same as `mobile` and root, with and
  without the GPU entitlements.
- **Source:** iOS 16.6, 2026-12-02: `sys-exc.c`, `sys-exc-results-2026-12-02.txt`.
- **The full trap route works too:** a handler thread that receives the exception
  (`EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES`, as Firefox's `WasmSignalHandlers.cpp` sets it)
  can read the faulting thread's state with `thread_get_state`, move its PC, write it back with
  `thread_set_state`, reply `KERN_SUCCESS`, and the faulting thread resumes at the new PC. For
  a load from a `PROT_NONE` page (`EXC_BAD_ACCESS`, with the address) and for `udf`
  (`EXC_BAD_INSTRUCTION`); as `mobile`, signed plainly and with `firefox-ent.xml`. Source:
  `machtrap.c`, `machtrap-results-2026-12-02.txt`; Firefox's wasm traps work this way from
  `+ios6`.
- **A10:** `x11/docs/mozjs-jit-plan.md` reports an `EXC_GUARD` kill for setting exception
  ports on iPadOS 17.6.1 (2026-07). **Unverified:** whether that still happens there, or for a
  non-platform (sandboxed app) process; rerun `sys-exc.c` to check.
- **In code:** a Mach-based fault handler (Firefox's and SpiderMonkey's wasm trap handler on
  Darwin) can be used here. This wiki said the opposite until 2026-12-02, and Firefox patch
  0012 (wasm off) and mozjs patch 0005 relied on the A10 result; both were dropped on
  2026-12-02.

## Related

- Moving a *thread* port to another process is a different matter and is fatal: see
  `processes-and-ipc.md`.
- Exception ports set *for a child at spawn* (`posix_spawnattr_setexceptionports_np`):
  `processes-and-ipc.md`.
