#!/usr/bin/env python3
"""PKWARE Data Compression Library "implode" decoder (port of Mark Adler's blast.c, zlib contrib).

DOS Gods packs its P* files with it (UNPACK.EXE names "PKWARE Data Compression Library 1.02"). Header byte 0:
0 = literals stored as 8 bits, 1 = Huffman-coded literals; byte 1: dictionary size bits (4-6).

usage: blast.py IN OUT
"""
import sys

MAXBITS = 13
LITLEN = [11, 124, 8, 7, 28, 7, 188, 13, 76, 4, 10, 8, 12, 10, 12, 10, 8, 23, 8, 9, 7, 6, 7, 8, 7, 6, 55, 8, 23,
          24, 12, 11, 7, 9, 11, 12, 6, 7, 22, 5, 7, 24, 6, 11, 9, 6, 7, 22, 7, 11, 38, 7, 9, 8, 25, 11, 8, 11, 9, 12,
          8, 12, 5, 38, 5, 38, 5, 11, 7, 5, 6, 21, 6, 10, 53, 8, 7, 24, 10, 27, 44, 253, 253, 253, 252, 252, 252, 13,
          12, 45, 12, 45, 12, 61, 12, 45, 44, 173]
LENLEN = [2, 35, 36, 53, 38, 23]
DISTLEN = [2, 20, 53, 230, 247, 151, 248]
BASE = [3, 2, 4, 5, 6, 7, 8, 9, 10, 12, 16, 24, 40, 72, 136, 264]
EXTRA = [0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8]


def construct(rep):
    """Run-length list of code lengths -> (count per length, symbols in canonical order)."""
    lengths = []
    for b in rep:
        lengths += [b & 15] * ((b >> 4) + 1)
    count = [0] * (MAXBITS + 1)
    for ln in lengths:
        count[ln] += 1
    offs = [0] * (MAXBITS + 1)
    for ln in range(1, MAXBITS):
        offs[ln + 1] = offs[ln] + count[ln]
    symbol = [0] * len(lengths)
    for sym, ln in enumerate(lengths):
        if ln:
            symbol[offs[ln]] = sym
            offs[ln] += 1
    return count, symbol


LITCODE, LENCODE, DISTCODE = construct(LITLEN), construct(LENLEN), construct(DISTLEN)


class Bits:
    def __init__(self, data, pos):
        self.data, self.pos, self.buf, self.cnt = data, pos, 0, 0

    def bits(self, n):
        while self.cnt < n:
            if self.pos >= len(self.data):
                raise ValueError("ran out of input")
            self.buf |= self.data[self.pos] << self.cnt
            self.pos += 1
            self.cnt += 8
        v = self.buf & ((1 << n) - 1)
        self.buf >>= n
        self.cnt -= n
        return v

    def decode(self, h):
        count, symbol = h
        code = first = index = 0
        for ln in range(1, MAXBITS + 1):
            code |= self.bits(1) ^ 1                    # codes are stored inverted
            c = count[ln]
            if code < first + c:
                return symbol[index + code - first]
            index += c
            first = (first + c) << 1
            code <<= 1
        raise ValueError("bad code")


def explode(data):
    lit, dictbits = data[0], data[1]
    if lit > 1 or not 4 <= dictbits <= 6:
        raise ValueError(f"not a DCL stream (header {data[:2].hex()})")
    s = Bits(data, 2)
    out = bytearray()
    while True:
        if s.bits(1):
            sym = s.decode(LENCODE)
            ln = BASE[sym] + s.bits(EXTRA[sym])
            if ln == 519:
                return bytes(out)
            shift = 2 if ln == 2 else dictbits
            dist = (s.decode(DISTCODE) << shift) + s.bits(shift) + 1
            if dist > len(out):
                raise ValueError("distance too far back")
            for _ in range(ln):
                out.append(out[-dist])
        else:
            out.append(s.decode(LITCODE) if lit else s.bits(8))


if __name__ == "__main__":
    open(sys.argv[2], "wb").write(explode(open(sys.argv[1], "rb").read()))
