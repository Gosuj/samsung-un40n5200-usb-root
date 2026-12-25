#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-only
"""Patch a copy of the TV's own /lib/libkUEPUser.so to allow unsigned scripts.

This does NOT ship Samsung's library.  Copy it from your own TV first:
    cp /lib/libkUEPUser.so /opt/dsh/overlay/libkUEPUser_orig.so
then run this script on a PC:
    python3 tools/patch_uep_lib.py libkUEPUser_orig.so libkUEPUser_patch.so

The two exported entry points are Thumb-2 code and are replaced with
`movs r0, #1; bx lr` (bytes 01 20 70 47; nonzero = allowed; bash's uep_verify
treats nonzero as valid). Offsets for T-KTSNAKUC-1350.7's libkUEPUser.so
(43096 bytes):
  verifyFileWihtoutKey @ 0x4220
  verifyFile           @ 0x45f0
The kernel UEP gate patch in the stage is what allows unsigned ELF/.so files;
this library patch removes the script-file UEP check for bash.
"""
import argparse
import sys


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("input", help="unmodified libkUEPUser.so copied from the TV")
    ap.add_argument("output")
    a = ap.parse_args()
    data = bytearray(open(a.input, "rb").read())
    if len(data) < 0x4600:
        raise SystemExit("input is too small to be libkUEPUser.so")
    orig_4220 = bytes.fromhex("2de9f04f0446d64b")
    orig_45f0 = bytes.fromhex("08461146fff72eba")
    if bytes(data[0x4220:0x4228]) != orig_4220 or bytes(data[0x45f0:0x45f8]) != orig_45f0:
        raise SystemExit(
            "unexpected library bytes at patch offsets; this libkUEPUser.so is "
            "probably from a different firmware. Update the offsets in this "
            "script (see docs/ADAPTING.md) before patching.")
    # Thumb-2: movs r0, #1 ; bx lr
    patch = bytes.fromhex("01207047")
    data[0x4220:0x4224] = patch
    data[0x45f0:0x45f4] = patch
    open(a.output, "wb").write(data)
    print(f"wrote {a.output} ({len(data)} bytes)")


if __name__ == "__main__":
    main()
