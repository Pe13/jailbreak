// machtrap: does Firefox's Darwin wasm trap route work on iOS? (signals-and-exceptions.md)
// A handler thread receives the faulting thread's exception on a port set with
// thread_set_exception_ports(EXC_MASK_BAD_ACCESS|EXC_MASK_BAD_INSTRUCTION,
// EXCEPTION_DEFAULT|MACH_EXCEPTION_CODES) -- exactly WasmSignalHandlers.cpp -- then reads the
// faulting thread's state, moves its PC to a recovery function, writes the state back and
// replies KERN_SUCCESS. Cases: a load from a PROT_NONE page (bad access) and `udf` (bad
// instruction). Each case passes if the faulting thread resumes in the recovery function.
//
// Build: aarch64-apple-darwin-clang -arch arm64 -miphoneos-version-min=16.0 -O1 \
//          -isysroot ~/cctools/SDK/iPhoneOS.sdk machtrap.c -o machtrap
// Sign:  ldid -S machtrap   (also tried with ../build_info/iosc-gpu-client-ent.xml)
// Run:   as mobile from /var/jb/var/mobile/tmp/<dir>; delete afterwards.
#include <mach/mach.h>
#include <pthread.h>
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#pragma pack(4)
typedef struct {
  mach_msg_header_t Head;
  mach_msg_body_t msgh_body;
  mach_msg_port_descriptor_t thread;
  mach_msg_port_descriptor_t task;
  NDR_record_t NDR;
  exception_type_t exception;
  mach_msg_type_number_t codeCnt;
  int64_t code[2];
  mach_msg_trailer_t trailer;
} ExcRequest;
typedef struct {
  mach_msg_header_t Head;
  NDR_record_t NDR;
  kern_return_t RetCode;
} ExcReply;
#pragma pack()

static mach_port_t gPort;
static volatile int gRecovered;
static volatile int gHandled;
static volatile kern_return_t gGetKr = -1, gSetKr = -1;
static volatile int gExc;
static volatile uint64_t gAddr;

__attribute__((noinline)) static void recovery(void) {
  gRecovered = 1;
  pthread_exit(NULL);  // the faulting thread ends here
}

static void *handler(void *arg) {
  (void)arg;
  for (;;) {
    ExcRequest req;
    memset(&req, 0, sizeof req);
    kern_return_t kr = mach_msg(&req.Head, MACH_RCV_MSG, 0, sizeof req, gPort,
                                MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
    if (kr != KERN_SUCCESS) { printf("  mach_msg receive: %d\n", kr); return NULL; }
    gHandled = 1;
    gExc = req.exception;
    gAddr = req.codeCnt > 1 ? (uint64_t)req.code[1] : 0;
    mach_port_t thread = req.thread.name;
    arm_thread_state64_t st;
    mach_msg_type_number_t cnt = ARM_THREAD_STATE64_COUNT;
    gGetKr = thread_get_state(thread, ARM_THREAD_STATE64, (thread_state_t)&st, &cnt);
    if (gGetKr == KERN_SUCCESS) {
      arm_thread_state64_set_pc_fptr(st, (void *)recovery);
      gSetKr = thread_set_state(thread, ARM_THREAD_STATE64, (thread_state_t)&st, cnt);
    }
    ExcReply rep;
    memset(&rep, 0, sizeof rep);
    rep.Head.msgh_bits = MACH_MSGH_BITS(MACH_MSGH_BITS_REMOTE(req.Head.msgh_bits), 0);
    rep.Head.msgh_remote_port = req.Head.msgh_remote_port;
    rep.Head.msgh_size = sizeof rep;
    rep.Head.msgh_id = req.Head.msgh_id + 100;
    rep.NDR = NDR_record;
    rep.RetCode = (gGetKr == KERN_SUCCESS && gSetKr == KERN_SUCCESS) ? KERN_SUCCESS : KERN_FAILURE;
    mach_msg(&rep.Head, MACH_SEND_MSG, sizeof rep, 0, MACH_PORT_NULL, MACH_MSG_TIMEOUT_NONE,
             MACH_PORT_NULL);
    mach_port_deallocate(mach_task_self(), req.thread.name);
    mach_port_deallocate(mach_task_self(), req.task.name);
  }
}

static int gCase;
static void *faulter(void *arg) {
  (void)arg;
  thread_port_t self = mach_thread_self();
  kern_return_t kr = thread_set_exception_ports(
      self, EXC_MASK_BAD_ACCESS | EXC_MASK_BAD_INSTRUCTION, gPort,
      EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES, THREAD_STATE_NONE);
  mach_port_deallocate(mach_task_self(), self);
  printf("  thread_set_exception_ports: %d\n", kr);
  fflush(stdout);
  if (gCase == 0) {
    volatile int *p = mmap(NULL, 16384, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
    (void)*p;
  } else {
    __asm__ volatile(".inst 0x00000000");  // udf #0
  }
  printf("  FAIL: fault returned normally\n");
  return NULL;
}

int main(void) {
  setvbuf(stdout, NULL, _IONBF, 0);
  mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &gPort);
  mach_port_insert_right(mach_task_self(), gPort, gPort, MACH_MSG_TYPE_MAKE_SEND);
  pthread_t h;
  pthread_create(&h, NULL, handler, NULL);
  pthread_detach(h);
  const char *names[] = {"load from PROT_NONE (EXC_BAD_ACCESS)", "udf (EXC_BAD_INSTRUCTION)"};
  for (gCase = 0; gCase < 2; gCase++) {
    gRecovered = gHandled = 0; gGetKr = gSetKr = -1;
    printf("== %s\n", names[gCase]);
    pthread_t t;
    pthread_create(&t, NULL, faulter, NULL);
    pthread_join(t, NULL);
    printf("  handled=%d exception=%d addr=0x%llx get_state=%d set_state=%d recovered=%d -> %s\n",
           gHandled, gExc, (unsigned long long)gAddr, gGetKr, gSetKr, gRecovered,
           gRecovered ? "PASS" : "FAIL");
  }
  return 0;
}
