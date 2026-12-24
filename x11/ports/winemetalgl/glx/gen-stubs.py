#!/usr/bin/env python3
"""gen-stubs.py <gl_commands.gen.json> <out.S>: libGL's gl* entry points.

One per function WineMetalGL's core knows (its generated list, so a new core brings its own). Each
jumps through a table slot; glx.c fills the table from wmgl_get_proc_address when the library loads."""
import json, sys

names = sorted(n for n in json.load(open(sys.argv[1])) if n.startswith('gl'))
with open(sys.argv[2], 'w') as out:
    w = out.write
    w('.section __TEXT,__text,regular,pure_instructions\n.build_version ios, 16, 0\n')
    for i, n in enumerate(names):
        w(f'.globl _{n}\n.p2align 2\n_{n}:\n adrp x16, _metalgl_table@PAGE+{i * 8}\n'
          f' ldr x16, [x16, _metalgl_table@PAGEOFF+{i * 8}]\n br x16\n')
    w('.section __TEXT,__cstring,cstring_literals\n')
    for i, n in enumerate(names):
        w(f'L{i}: .asciz "{n}"\n')
    w('.section __DATA,__const\n.globl _metalgl_names\n.private_extern _metalgl_names\n.p2align 3\n_metalgl_names:\n')
    for i in range(len(names)):
        w(f' .quad L{i}\n')
    w(' .quad 0\n.globl _metalgl_table\n.private_extern _metalgl_table\n')
    w(f'.zerofill __DATA,__bss,_metalgl_table,{len(names) * 8},3\n.subsections_via_symbols\n')
