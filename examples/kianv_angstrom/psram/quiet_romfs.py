"""Disable the login graphic in a KianV ROMFS image without moving files."""

from pathlib import Path
from struct import iter_unpack, pack_into, unpack_from
import sys


def quiet_romfs(image, script):
    if len(image) < 16 or image[:8] != b"-rom1fs-":
        raise ValueError("Expected a ROMFS image")
    size = unpack_from(">I", image, 8)[0]
    start = image.find(script)
    header = start - 32
    name = b"kianv-motd.sh".ljust(16, b"\0")
    if (len(script) < 2 or header < 16 or start % 16 or size > len(image)
            or start + len(script) > size or image.count(script) != 1
            or image[header + 16:start] != name
            or unpack_from(">I", image, header + 8)[0] != len(script)):
        raise ValueError("Cannot identify the original ROMFS login script")

    changed = bytearray(image)
    changed[start:start + len(script)] = b"#" + b" " * (len(script) - 2) + b"\n"
    # ROMFS checks the first 512 bytes. File metadata has its own checksum.
    checked_size = min(size, 512) & ~3
    if start < checked_size:
        pack_into(">I", changed, 12, 0)
        checksum = -sum(word for (word,) in iter_unpack(">I", changed[:checked_size]))
        pack_into(">I", changed, 12, checksum & 0xffffffff)
    return changed


if __name__ == "__main__":
    source, motd, destination = map(Path, sys.argv[1:])
    destination.write_bytes(quiet_romfs(source.read_bytes(), motd.read_bytes()))
