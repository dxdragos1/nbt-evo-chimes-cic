#!/usr/bin/env python3
"""Patches the v1.0.1 install menu (SH4 binary): one entry per chime style, and no automatic install.

The input is the UNPATCHED v1.0.1 instmenu, e.g. from the upstream repository:
  git show a400fa8:stick/INSTMENU/instmenu > instmenu.orig      (Git Bash or cmd, not PowerShell: it damages binaries)
  python source/patch_menu.py instmenu.orig stick/INSTMENU/instmenu

ITEMS is the menu: (text on the screen, choice given to copie_scr.sh). At most 8 entries. A new choice also needs a
line in copie_scr.plain.sh, a folder in stick/GONGS/SETS and its name in gong.sh. "cancel" must stay as it is.
The menu itself is under the PolyForm Noncommercial License 1.0.0, see README.md.
"""
import hashlib
import struct
import sys

ITEMS = [
    ("BMW", "bmw"),
    ("BMW i", "bmwi"),
    ("MINI", "mini"),
    ("Rolls-Royce", "rr"),
    ("Original chimes", "both"),
    ("Close", "cancel"),
]
CREDITS = "v1.1.0 credits dxdragos1, KClemente"

ORIG_SHA256 = "0cdbfa12f0082350f62d3262df8a9205f4f1119eb2704814fb2c725c875bc694"
BASE = 0x8040000                    # load address of the file
FUNC, FUNC_END = 0x8046E00, 0x8046F1C   # the function that fills the list of entries: replaced
CREDITS_PTR = 0x8045198             # pointer to the credits text
TIMEOUT_PTR = 0x80475D4             # pointer to the choice made after 59 s without input ("cpl" = install)
STR_CPL, STR_CREDITS, STR_CANCEL = 0x804C614, 0x804C618, 0x804C65C

TEXTS = [  # (old, new): written in place, so the new text can't be longer
    ("Installs the 4 NBT Evo chimes, your own sounds are saved first.", ""),
    ("To switch back, plug in the stick and choose Original chimes.", ""),
    ("If you don't select any option with the iDrive knob", "Pick a style. Your own sounds are saved first."),
    ("within the given time, the script will install automatically",
     "Without a choice, the menu closes and changes nothing."),
    ("NBT Evo for CIC", "Choose a style"),
    ("NBT Evo", "Chimes"),
    ("Auto install in %ds", "Closing in %ds"),
    ("Installing", "Closing"),
]


def main(src, dst):
    orig = open(src, "rb").read()
    if hashlib.sha256(orig).hexdigest() != ORIG_SHA256:
        sys.exit("%s is not the unpatched v1.0.1 instmenu" % src)
    if not 1 <= len(ITEMS) <= 8:
        sys.exit("1 to 8 entries")
    b = bytearray(orig)

    def pointer(addr, old, new):
        o = addr - BASE
        assert b[o:o + 4] == struct.pack("<I", old)
        b[o:o + 4] = struct.pack("<I", new)

    # the new function: copies the table below to the list and returns the number of entries
    code = struct.pack(
        "<12H",
        0x62F2,                     # mov.l @r15,r2      the list
        0xC705,                     # mova  table,r0
        0x6103,                     # mov   r0,r1
        0xE300 | 2 * len(ITEMS),    # mov   #words,r3
        0x6516,                     # mov.l @r1+,r5
        0x2252,                     # mov.l r5,@r2
        0x7204,                     # add   #4,r2
        0x4310,                     # dt    r3
        0x8BFA,                     # bf    the mov.l @r1+
        0xE000 | len(ITEMS),        # mov   #entries,r0
        0x000B,                     # rts
        0x0009,                     # nop
    )
    strings, table = b"", []
    at = FUNC + len(code) + 8 * len(ITEMS)
    for text in [t for item in ITEMS for t in item] + [CREDITS]:
        table.append(at + len(strings))
        strings += text.encode("ascii") + b"\0"
    new = code + struct.pack("<%dI" % (2 * len(ITEMS)), *table[:-1]) + strings
    if len(new) > FUNC_END - FUNC:
        sys.exit("the texts are %d bytes too long" % (len(new) - (FUNC_END - FUNC)))
    b[FUNC - BASE:FUNC - BASE + len(new)] = new
    pointer(CREDITS_PTR, STR_CREDITS, table[-1])
    pointer(TIMEOUT_PTR, STR_CPL, STR_CANCEL)

    for old, text in TEXTS:
        o, n = old.encode("ascii"), text.encode("ascii")
        assert len(n) <= len(o)
        i, found = -1, 0
        while (i := orig.find(o + b"\0", i + 1)) >= 0:
            b[i:i + len(o)] = n.ljust(len(o), b"\0")
            found += 1
        assert found, old
    open(dst, "wb").write(b)
    print("%s: %d entries, %d of %d bytes used" % (dst, len(ITEMS), len(new), FUNC_END - FUNC))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
