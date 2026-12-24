#!/usr/bin/env python3
"""gen-stubs.py <GL/glext.h> <out.S> <exports>...: the entry points of the default libGL.

One per gl* and glX* function that a library exports (the lists are `nm -gUj` output),
except those dispatch.c defines itself. Each jumps through a table slot; an empty slot goes to
dispatch.c's gl_slow(index), which picks the library or reports the missing function. Functions that
only glext.h names get a hidden stub, for glXGetProcAddress."""
import re, sys

own = set(re.findall(r'^EXPORT\b.*?\b(glX\w+)\(', open(sys.argv[0].replace('gen-stubs.py', 'dispatch.c')).read(), re.M))
exported = {n[1:] for f in sys.argv[3:] for n in open(f).read().split() if re.match(r'_gl(X?[A-Z])', n)} - own
hidden = set(re.findall(r'APIENTRY (gl[A-Z]\w*) \(', open(sys.argv[1]).read())) - exported - own
names = sorted(exported | hidden)          # dispatch.c looks names up with bsearch
with open(sys.argv[2], 'w') as out:
    w = out.write
    w('.section __TEXT,__text,regular,pure_instructions\n.build_version ios, 16, 0\n')
    for i, n in enumerate(names):
        w(f'.globl _{n}\n' + (f'.private_extern _{n}\n' if n in hidden else '') +
          f'.p2align 2\n_{n}:\n adrp x16, _gl_table@PAGE+{i * 8}\n ldr x16, [x16, _gl_table@PAGEOFF+{i * 8}]\n'
          f' cbz x16, 1f\n br x16\n1: mov w17, #{i}\n b Lslow\n')
    # gl_slow(index), keeping every argument register of the interrupted call
    w('Lslow:\n stp x29, x30, [sp, #-16]!\n mov x29, sp\n sub sp, sp, #208\n')
    for r in range(0, 8, 2):
        w(f' stp x{r}, x{r + 1}, [sp, #{r * 8}]\n stp q{r}, q{r + 1}, [sp, #{80 + r * 16}]\n')
    w(' str x8, [sp, #64]\n mov w0, w17\n bl _gl_slow\n mov x16, x0\n ldr x8, [sp, #64]\n')
    for r in range(0, 8, 2):
        w(f' ldp x{r}, x{r + 1}, [sp, #{r * 8}]\n ldp q{r}, q{r + 1}, [sp, #{80 + r * 16}]\n')
    w(' mov sp, x29\n ldp x29, x30, [sp], #16\n br x16\n')
    w('.section __TEXT,__cstring,cstring_literals\n')
    for i, n in enumerate(names):
        w(f'L{i}: .asciz "{n}"\n')
    for sym, val in (('gl_names', lambda i, n: f'L{i}'), ('gl_stubs', lambda i, n: f'_{n}')):
        w(f'.section __DATA,__const\n.globl _{sym}\n.private_extern _{sym}\n.p2align 3\n_{sym}:\n')
        for i, n in enumerate(names):
            w(f' .quad {val(i, n)}\n')
    w(f'.globl _gl_count\n.private_extern _gl_count\n_gl_count: .long {len(names)}\n')
    w('.globl _gl_table\n.private_extern _gl_table\n')
    w(f'.zerofill __DATA,__bss,_gl_table,{len(names) * 8},3\n.subsections_via_symbols\n')
