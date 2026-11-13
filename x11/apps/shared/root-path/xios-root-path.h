/*
 * xios-root-path.h: absolute paths under the jailbreak root, fixed at build time.
 *
 *   ROOT_PATH("/tmp/x.sock")      -> "/var/jb/tmp/x.sock" on rootless, "/tmp/x.sock" on rootful
 *   ROOT_PATH_NS(@"/tmp/x.sock")  -> the same as an NSString
 *
 * The build passes the prefix with -DXIOS_PREFIX=$(MEMO_PREFIX), without quotes so it survives
 * make, shell and meson unchanged.
 *
 * Not Theos's rootless.h: its ROOT_PATH asks libroot.dylib at runtime, and on Dopamine that answers
 * /private/preboot/<96 hex>/dopamine-xxx/procursus/... (about 150 characters). A Unix socket path is
 * limited to 104 bytes, so sockets can't be created there. See ROADMAP R18.
 */
#ifndef XIOS_ROOT_PATH_H
#define XIOS_ROOT_PATH_H

#ifndef XIOS_PREFIX
#error "Build with -DXIOS_PREFIX=$(MEMO_PREFIX), which $(XIOS_ROOT_CFLAGS) provides"
#endif

#define XIOS_ROOT_STR_(x) #x
#define XIOS_ROOT_STR(x) XIOS_ROOT_STR_(x)

#define ROOT_PATH(path) XIOS_ROOT_STR(XIOS_PREFIX) path
#define ROOT_PATH_NS(path) @XIOS_ROOT_STR(XIOS_PREFIX) path

#endif
