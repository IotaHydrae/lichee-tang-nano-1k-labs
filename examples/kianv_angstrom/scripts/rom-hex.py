"""Convert little-endian RV32 instructions to words for $readmemh."""

from pathlib import Path
import struct
import sys


source, destination = map(Path, sys.argv[1:])
program = source.read_bytes()
if not program or len(program) > 1024 or len(program) % 4:
    raise SystemExit("Expected 1 to 256 complete RV32 instructions")
words = struct.iter_unpack("<I", program)
destination.write_text("".join(f"{word:08x}\n" for (word,) in words))
