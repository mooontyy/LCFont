#!/usr/bin/env python3
"""Verify the built file is a 64-bit arm64 Mach-O dynamic library."""
import struct
import sys

path = sys.argv[1]
with open(path, "rb") as f:
    header = f.read(32)

if len(header) < 32:
    sys.exit(f"error: {path} is too small to be a Mach-O")

magic, cpu_type, _cpu_sub, file_type = struct.unpack("<IIII", header[:16])
MH_MAGIC_64 = 0xFEEDFACF
CPU_TYPE_ARM64 = 0x0100000C
MH_DYLIB = 0x6

if magic != MH_MAGIC_64:
    sys.exit(f"error: bad Mach-O magic {magic:#x}")
if cpu_type != CPU_TYPE_ARM64:
    sys.exit(f"error: not arm64 (cpu_type {cpu_type:#x})")
if file_type != MH_DYLIB:
    sys.exit(f"error: not a dylib (file_type {file_type:#x})")

print(f"OK: {path} is an arm64 Mach-O dylib")
