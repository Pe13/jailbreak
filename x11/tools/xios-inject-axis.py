#!/usr/bin/env python3
# Run on the iPad. XIOS_IN_MOTION to x,y (fb px), then n XIOS_IN_AXIS finger records of dy px
# (fb px, sent as 1/256) every 16 ms, then a stop record (state bit0), as the Xios app does.
# usage: xios-inject-axis.py <input socket> <x> <y> <n> <dy> [source 0 finger|1 wheel] [nostop]
import socket,struct,sys,time
# Used for ROADMAP R30 (kinetic scrolling): grim right after the stop and 2 s later; a
# client that flings has moved in between. Sockets: the slot's iosc-<slot>-input.sock (KDE,
# niri) or mutter-<slot>-input.sock (GNOME).
F='<8I'; M=0x584D5331
def i(v): return v & 0xffffffff
sock,x,y,n,dy=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),int(sys.argv[4]),float(sys.argv[5])
src=int(sys.argv[6]) if len(sys.argv)>6 else 0
s=socket.socket(socket.AF_UNIX); s.connect(sock)
s.sendall(struct.pack(F,M,1,1,0,0,0,0,0)); s.recv(32)
s.sendall(struct.pack(F,M,0x100,0,0,x,y,0,0)); time.sleep(0.3)
for k in range(n):
    s.sendall(struct.pack(F,M,0x108,0,0,0,i(int(dy*256)),src,0)); time.sleep(0.016)
if 'nostop' not in sys.argv:
    s.sendall(struct.pack(F,M,0x108,1,0,0,0,src,0))
time.sleep(0.1)
