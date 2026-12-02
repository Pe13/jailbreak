# JIT memory

A JIT compiler writes machine code at run time and then jumps to it, so it needs memory it can
first write and then execute. "JIT memory" is that region and the way the program gets
permission to do both:

- **RWX**: readable, writable and executable at once. Simple, and a security risk: a bug that
  lets an attacker write memory lets them plant code that runs.
- **W^X ("write xor execute")**: a page is writable or executable, never both. The JIT flips it
  with `mprotect` (writable, write the code, executable, run). A system call per flip.
- **Fast W^X**: memory mapped with `MAP_JIT`, which each *thread* switches between writable and
  executable with a CPU register write, no system call: `pthread_jit_write_protect_np` on
  macOS, `be_memory_inline_jit_restrict_*` (BrowserEngineCore) on iOS 17.4 and later
  (**Unverified:** not checked on a 17.4 device; on 16.6 BrowserEngineCore doesn't exist,
  `ports-frameworks-results-2026-12-02.txt`).
- **Dual mapping**: two views of the same physical pages, one read/execute and one read/write
  (`vm_remap`). Code is written through one address and run from the other, with no flips.

**Short version:** on Dopamine, W^X with `mprotect` flips works with no entitlement, whatever
the pages' starting protection, and so does a dual mapping once each page has been faulted in
through the executable view. RWX maps but dies on the first instruction; `MAP_JIT` and the
`pthread_jit_*` calls don't exist. Take a JIT's macOS code path minus `MAP_JIT`, or its
"separated W^X" path. Decommit by making pages writable first. Fit reservations in about 7 GiB, or get the
extended-addressing entitlement.

## What works on iOS 16.6 (Dopamine)

- **You see** (when it doesn't): SIGBUS (`EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE`) on the
  first instruction of generated code; `mmap` failing with EINVAL when `MAP_JIT` is passed.
- **Source:** `x11/linux-build/probes-ios-platform/jitmodes.c`, results in
  `jitmodes-results-2026-12-01.txt`. Each case writes `mov w0, #42; ret`, runs it and checks
  the result, in its own process. Signed with Firefox's entitlements (`firefox-ent.xml`) and
  again with `dynamic-codesigning` added: identical results (**Unverified** for the
  none-first and fixed-rw rows: the saved `dynamic-codesigning` run, rerun as
  `jg-jitmodes-rerun-results-2026-12-02.txt`, predates them). RWX re-measured with
  `jg-rwx-exec.c` (`jg-rwx-exec-results-2026-12-02.txt`): running and repatching in place are
  both killed by SIGBUS. The process is a platform binary
  with `get-task-allow` and is **not** `CS_DEBUGGED` (no debugger attached).

| Technique | Result |
|---|---|
| map read/execute, `mprotect` read/write, write, `mprotect` read/execute | works |
| map read/write, write, `mprotect` read/execute | works |
| map `PROT_NONE` (a reservation), then read/write, write, then read/execute | works |
| reserve 64 MB `MAP_NORESERVE`, commit with `mmap(MAP_FIXED)` read/write, write, `mprotect` read/execute | works |
| dual mapping: map read/execute, `vm_remap` a second view, `vm_protect` it read/write, write there, run the first | works |
| map read/write/execute, write, run | **killed, SIGBUS** on the first instruction fetch |
| `mmap(MAP_JIT)` | **EINVAL**, with or without `dynamic-codesigning` |

So W^X works whatever protection the pages start with, and there is no fast W^X:
`pthread_jit_write_protect_np`, `pthread_jit_write_protect_supported_np` and
`pthread_jit_write_with_callback_np` are absent from libSystem on iOS 16.6
(`sysapis.c`, see `sdk-availability.md`), and `MAP_JIT` is refused.

## Dual mapping: fault each page in through the executable view first

- **You see:** a JIT pool that reserves, remaps an alias, sets protections, then writes code
  through the alias: SIGBUS on executing it, though the same steps work on a single page.
- **Fact:** iOS won't fault a dirty anonymous page into a fresh executable mapping, but it
  will re-protect a page that already has an entry there. Make each page read/write through
  the *executable* view, touch it, flip it to read/execute; from then on writes through the
  read/write alias are executed with no further `mprotect`. The executable view's *maximum*
  protection must stay RWX, or that first flip fails.
- **Source:** iOS 16.6, 2026-12-02: `jg-alias-order.c`, `jg-alias-order-results-2026-12-02.txt`
  (JSC's order, locking protections and then writing through the alias, dies with SIGBUS;
  faulting the page in through the executable view first, executing it first, or plain
  `mprotect` flips all work). First found on the A10, iPadOS 17.6.1, 2026-08-06:
  `x11/linux-build/probes-bun-jit/` (`alias-order.c`, `jsc-pool-sim.c`).
- **In code:** Bun's `x11/linux-build/patches/bun-webkit/0002-ios-separated-wx-jit.patch` does the flip in
  `OSAllocator::commit()`. The same probes measured an `mprotect` read/write + read/execute
  round trip at 2.87 µs.

## Remapping signed code: whole `__TEXT` only (libffi)

- **You see:** SIGBUS with the PC in a `mapped file` region marked `r--`, one frame above GLib
  or libffi, whenever a closure runs (GJS callbacks, Python `ctypes` callbacks), as root too.
  Re-signing doesn't help.
- **Fact:** a single page of a signed dylib remapped with `vm_remap` (copying or not) is
  reported `cur=r-x max=rwx`, but `vm_region` shows it `r--` (max `rw-`) and calling it gives
  SIGBUS. `vm_protect` to `r-x` fails (kr 2); to `rw-` succeeds, but then `mprotect(r-x)` fails
  with EACCES. `mmap` of the signed file with `r-x` also maps `r--`. Remapping the dylib's
  **entire** `__TEXT` gives `r-x` and stays callable. The return values of `vm_remap` can't
  be trusted: check the region with `vm_region`.
- **Source:** iOS 16.6, 2026-12-02: `jg-remap-lib.c`, `jg-remap-lib-results-2026-12-02.txt`.
  First seen porting libffi (FIX_STRATEGIES 8.56; libffi PR #621).
- **In code:** `x11/ports/libffi/patches/0001-ios-whole-dylib-trampolines.patch`.

## Decommitting (giving pages back while keeping the address range)

- **Source:** `x11/linux-build/probes-ios-platform/jitmem.c`, results in
  `jitmem-decommit-results-2026-12-01.txt`.
- `mmap(MAP_FIXED, PROT_NONE)` over pages that were once executable fails with **ENOMEM**.
- `madvise(MADV_FREE_REUSABLE)` fails with **EINVAL** on read/execute or `PROT_NONE` pages; it
  needs them writable. `MADV_DONTNEED` works on read/execute pages.
- `mprotect(PROT_NONE)` then `madvise(MADV_FREE_REUSE)` to recommit works.

## How others do it

- **Firefox** (our patch 0012): reserves read/execute, flips with `mprotect`, decommits by
  making pages writable, `MADV_FREE_REUSABLE`, then `PROT_NONE`. The belief behind it, that pages
  become executable only if mapped executable from the start, doesn't reproduce: the
  rw-first, none-first and fixed-rw cases above all run, so the read/execute reservation is
  harmless but not required. (**Unverified:** the `KERN_CODESIGN_ERROR` wording once quoted
  for it; it isn't in patch 0012.)
- **Ladybird** (`Libraries/LibJS/Rust/src/jit/executable_memory.rs`): on iOS maps chunks
  read/execute and flips pages with `mprotect`; `MAP_JIT` with `pthread_jit_write_protect_np`
  on macOS only.
- **Bun / JavaScriptCore**: separated W^X heap with a dual mapping, faulted in as above;
  JSC's RWX pool path is unusable here.
- **MeloNX** (`/home/pi/repos/MeloNX`, a Switch emulator): needs `dynamic-codesigning`
  (TrollStore) or `CS_DEBUGGED` (a debugger attached by StikDebug or SideStore), then maps
  read/write and flips to read/execute (`JITChecker.swift`). On iOS 26 with TXM it uses a dual
  mapping (`DualMappedJitAllocator.cs`). On Dopamine neither condition is needed.
- More: `x11/docs/mozjs-jit-plan.md` (SpiderMonkey for GJS), `x11/linux-build/probes-qv4-jit/`
  (Qt's QML JIT).

## Address space

- **You see:** `mmap` of a large `PROT_NONE` reservation fails with ENOMEM (a wasm memory, a
  GC heap).
- **Fact:** without `com.apple.developer.kernel.extended-virtual-addressing` the largest
  single `mmap(PROT_NONE, MAP_NORESERVE)` is **7 GiB**, and a process can reserve **11 GiB**
  in all; with the entitlement, **53 GiB** single and 53-54 GiB in all. Same as `mobile` and
  root; the entitlement is honoured on an `ldid`-signed binary under Dopamine. (This page said
  "under 8 GiB, 32 GiB with the entitlement" until 2026-12-02, without a probe.)
- **Source:** iOS 16.6, 2026-12-02: `jg-addrspace.c`, `jg-addrspace-results-2026-12-02.txt`.
  Other devices and iOS versions may differ.
- **In code:** reservations must fit in about 7 GiB unless the process has the entitlement
  (owner's approval; Ladybird's JavaScript heap needs it).
