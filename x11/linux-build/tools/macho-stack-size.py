#!/usr/bin/env python3
"""macho-stack-size.py FILE BYTES - set the main thread's stack size (LC_MAIN) of a 64-bit Mach-O executable.

ld64 has -stack_size for this; ld64.lld accepts the option and writes 0. iOS gives 1 MiB when the field is 0.
The code signature becomes invalid: sign after.
"""
import struct
import sys

path, size = sys.argv[1], int(sys.argv[2], 0)
data = bytearray(open(path, 'rb').read())
if struct.unpack_from('<I', data)[0] != 0xfeedfacf:
    sys.exit(f'{path}: not a thin 64-bit Mach-O')
offset = 32
for _ in range(struct.unpack_from('<I', data, 16)[0]):
    command, length = struct.unpack_from('<II', data, offset)
    if command == 0x80000028:  # LC_MAIN: entryoff, stacksize
        struct.pack_into('<Q', data, offset + 16, size)
        break
    offset += length
else:
    sys.exit(f'{path}: no LC_MAIN')
open(path, 'wb').write(data)
