#!/usr/bin/env python3
"""Encodes copie_scr.plain.sh to stick/copie_scr.sh, as the CIC expects it (running it on an encoded file decodes it).

  python source/encode_copie_scr.py source/copie_scr.plain.sh stick/copie_scr.sh
"""
import sys


def step(s):
    r1 = ((s >> 1) | (s << 31)) & 0xFFFFFFFF
    r3 = (((r1 >> 16) & 0xFF) + r1) & 0xFFFFFFFF
    return (r3 - (((r3 >> 8) & 0xFF) << 16)) & 0xFFFFFFFF


def crypt(data):
    s, out = step(0x001BE3AC), bytearray()
    for c in data:
        out.append(c ^ (s & 0xFF))
        s = step(s)
    return bytes(out)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    data = open(sys.argv[1], "rb").read()
    if data.startswith(b"#!"):
        data = data.replace(b"\r\n", b"\n")  # the CIC's shell needs LF
    open(sys.argv[2], "wb").write(crypt(data))
