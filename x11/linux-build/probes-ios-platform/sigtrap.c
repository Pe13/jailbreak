// sigtrap: can a process on iOS catch its own memory faults with POSIX signals and resume
// (what Firefox's wasm trap handler does on Linux), now that Mach exception ports set by
// the process itself are fatal on iOS (EXC_GUARD)? Patch 0012 turned wasm off assuming
// Darwin has only the Mach path. Faults on a PROT_NONE page (SIGSEGV or SIGBUS), then on a
// `brk` (SIGTRAP), with SA_SIGINFO|SA_ONSTACK on an alternate stack as Firefox installs
// them; the handler moves the PC past the faulting instruction.
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/ucontext.h>

static volatile int hits;
static volatile int last_sig;
static volatile uintptr_t fault_addr;

static void handler(int sig, siginfo_t *info, void *ctx) {
  ucontext_t *uc = (ucontext_t *)ctx;
  hits++;
  last_sig = sig;
  fault_addr = (uintptr_t)info->si_addr;
  uc->uc_mcontext->__ss.__pc += 4;  // skip the faulting instruction (arm64: 4 bytes)
}

int main(void) {
  stack_t ss = {.ss_sp = malloc(65536), .ss_size = 65536, .ss_flags = 0};
  sigaltstack(&ss, NULL);
  struct sigaction sa;
  memset(&sa, 0, sizeof sa);
  sa.sa_sigaction = handler;
  sa.sa_flags = SA_SIGINFO | SA_NODEFER | SA_ONSTACK;
  sigemptyset(&sa.sa_mask);
  int r1 = sigaction(SIGSEGV, &sa, NULL), r2 = sigaction(SIGBUS, &sa, NULL), r3 = sigaction(SIGTRAP, &sa, NULL);
  sigaction(SIGILL, &sa, NULL);
  printf("sigaction SEGV %d BUS %d TRAP %d\n", r1, r2, r3);

  volatile uint32_t *p = mmap(NULL, 16384, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
  uint32_t v = 7;
  __asm__ volatile("ldr %w0, [%1]" : "+r"(v) : "r"(p) : "memory");  // faults
  printf("load from PROT_NONE: handler ran %d time(s), signal %d (SEGV %d, BUS %d), addr ok %d, resumed, v=%u\n",
         hits, last_sig, SIGSEGV, SIGBUS, fault_addr == (uintptr_t)p, v);

  hits = 0;
  __asm__ volatile("brk #0x1" ::: "memory");  // what a wasm trap instruction raises
  printf("brk: handler ran %d time(s), signal %d (TRAP %d, ILL %d), resumed\n", hits, last_sig, SIGTRAP, SIGILL);

  hits = 0;
  __asm__ volatile(".inst 0x00000000" ::: "memory");  // udf #0 (permanently undefined)
  printf("udf: handler ran %d time(s), signal %d (ILL %d), resumed\n", hits, last_sig, SIGILL);
  return 0;
}
