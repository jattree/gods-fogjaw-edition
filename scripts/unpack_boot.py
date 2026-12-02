#!/usr/bin/env python3
"""Unpack Gods (ST) main program, the format the stub at $2F8D4 decodes.

usage: unpack_boot.py MAIN.bin OUT.bin   (MAIN.bin loaded at $2F800; packed data at $2FD3A, output at $140)

Stream of blocks: u16le packed length (0 = end), then tokens until that many bytes are used:
  c < 0x80        c literal bytes follow
  c == 0xFF       u16le length, u16le offset: copy from block_start+offset
  0x80 <= c < 0xFF  length c&0x7F, u16le offset: copy from block_start+offset
block_start is where this block's output began; offsets are signed 16-bit.
"""
import struct, sys

def unpack(src, p):
    out = bytearray()
    while True:
        n, = struct.unpack('<H', src[p:p+2]); p += 2
        if n == 0: return bytes(out), p
        end = p + n
        base = len(out)
        while p < end:
            c = src[p]; p += 1
            if c < 0x80:
                out += src[p:p+c]; p += c
                continue
            if c == 0xFF:
                ln, = struct.unpack('<H', src[p:p+2]); p += 2
            else:
                ln = c & 0x7F
            off, = struct.unpack('<h', src[p:p+2]); p += 2
            s = base + off
            for i in range(ln):          # byte copy, overlap allowed
                out.append(out[s + i])

if __name__ == '__main__':
    src = open(sys.argv[1], 'rb').read()
    out, end = unpack(src, 0x2FD3A - 0x2F800)
    open(sys.argv[2], 'wb').write(out)
    print(f'unpacked {len(out)} bytes to $140..${0x140+len(out):X}; packed stream ended at ${0x2F800+end:X}')
