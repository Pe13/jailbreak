#!/usr/bin/env python3
# Run on the iPad. Sends raw XIOS_IN_KEY records, so a modifier can really be held,
# which iosc-input-test -k can't do: it only sets a flag, and KWin derives modifiers
# from key events. Mods bits: 1 Shift, 2 Ctrl, 4 Alt, 8 Super.
# usage: xios-inject-keys.py <input socket> <keysym>:<1 down|0 up>:<mods> ...
# Ctrl+C: xios-inject-keys.py /var/jb/tmp/iosc-input.sock 0xffe3:1:2 0x63:1:2 0x63:0:2 0xffe3:0:0
# An argument sleep:<seconds> keeps the connection open, for a key that must stay held.
import socket,struct,sys,time
F='<8I'; M=0x584D5331
s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1])
s.sendall(struct.pack(F,M,1,1,0,0,0,0,0)); s.recv(32)
for a in sys.argv[2:]:
    if a.startswith('sleep:'):
        time.sleep(float(a[6:])); continue
    k,st,mo=[int(x,0) for x in a.split(':')]
    s.sendall(struct.pack(F,M,0x102,st,0,0,0,k,mo)); time.sleep(0.15)
time.sleep(0.3)
