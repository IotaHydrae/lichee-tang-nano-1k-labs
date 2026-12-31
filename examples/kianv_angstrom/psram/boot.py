#!/usr/bin/env python3
"""Boot Linux from the Tang Nano 1K's U6 PSRAM over USB JTAG."""

import argparse
from collections import deque
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
from struct import iter_unpack
import subprocess
import sys
import tempfile
import time


HERE = Path(__file__).resolve().parent
CHUNK_BYTES = 8184
PACK_WORKERS = 6
IMAGES = (
    ("Image", 0x000000, 0x5f0000),
    ("sbi.bin", 0x5f0000, 0x010000),
    ("rootfs.romfs", 0x600000, 0x120000),
    ("ram.dtb", 0x7f0000, 0x010000),
)


def pack_chunk(netlist_text, destination, address, data):
    netlist = json.loads(netlist_text)
    words = [address, len(data) // 4]
    words.extend(word for (word,) in iter_unpack("<I", data))
    words.extend([0] * (2048 - len(words)))

    cells = netlist["modules"]["top"]["cells"]
    for lane in range(4):
        cell = cells[f"payload.0.{lane}"]
        if cell["type"] != "SP" or cell["attributes"]["BSRAM_SUBTYPE"] != "X9":
            raise ValueError("Unexpected payload block RAM mapping")
        for row in range(64):
            start = row * 32
            bits = (f"{(word >> (9 * lane)) & 0x1ff:09b}"
                    for word in reversed(words[start:start + 32]))
            cell["parameters"][f"INIT_RAM_{row:02X}"] = "".join(bits)

    routed = destination / f"{address:06x}.json"
    bitstream = routed.with_suffix(".fs")
    routed.write_text(json.dumps(netlist, separators=(",", ":")))
    subprocess.run(["gowin_pack", "-d", "GW1NZ-1", "--sspi_as_gpio", "-o", bitstream, routed],
                   check=True, timeout=20)
    routed.unlink()
    return bitstream


def load_sram(bitstream):
    result = subprocess.run(["openFPGALoader", "--board", "tangnano1k", "--write-sram", bitstream],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=10)
    if result.returncode or b"CRC check: Success" not in result.stdout:
        raise RuntimeError(result.stdout.decode(errors="replace"))
    return result.stdout


def verify_chunk(bitstream, openocd):
    load_sram(bitstream)
    time.sleep(0.08)
    result = subprocess.run([openocd, "-f", HERE / "sample.cfg"],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=10)
    if result.returncode:
        raise RuntimeError(result.stdout.decode(errors="replace"))
    samples = (int(line.split()[1], 16) for line in result.stdout.splitlines()
               if line.startswith(b"sample "))
    return tuple("".join(str(sample >> bit & 1) for bit in (51, 47, 49)) for sample in samples)


def upload(name, address, data, netlist_text, temporary, openocd, log):
    chunks = range(0, len(data), CHUNK_BYTES)
    pending = deque()

    def finish_chunk(index, future):
        bitstream = future.result()
        for attempt in range(1, 4):
            try:
                leds = verify_chunk(bitstream, openocd)
                status = ",".join(leds)
                passed = leds == ("101",) * 4
            except (RuntimeError, subprocess.TimeoutExpired) as error:
                status = str(error).strip()
                passed = False
            print(f"{name} {index}/{len(chunks)} 0x{bitstream.stem} "
                  f"attempt={attempt} RGB_N={status}", file=log, flush=True)
            if passed:
                if index == 1 or index % 32 == 0 or index == len(chunks):
                    print(f"  {name}: {index}/{len(chunks)} chunks verified", flush=True)
                bitstream.unlink()
                return
        raise RuntimeError(f"{name} failed readback at PSRAM offset 0x{bitstream.stem}: {status}")

    with ThreadPoolExecutor(PACK_WORKERS) as pool:
        for index, offset in enumerate(chunks, 1):
            future = pool.submit(pack_chunk, netlist_text, temporary, address + offset,
                                 data[offset:offset + CHUNK_BYTES])
            pending.append((index, future))
            if len(pending) == PACK_WORKERS:
                finish_chunk(*pending.popleft())
        while pending:
            finish_chunk(*pending.popleft())


def capture_console(build, openocd, seconds):
    command = [openocd, "-c", f"set seconds {seconds}; set stop_at_prompt 1",
               "-f", HERE / "capture-tiny-trace.cfg"]
    console_path = build / "boot.log"
    raw_path = build / "boot.capture.log"
    received = bytearray()
    with console_path.open("wb", buffering=0) as console, \
            raw_path.open("wb", buffering=0) as raw, \
            subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as capture:
        try:
            for line in capture.stdout:
                raw.write(line)
                if line.startswith(b"uart "):
                    byte = bytes((int(line.split()[1], 16),))
                    received.extend(byte)
                    console.write(byte)
                    sys.stdout.buffer.write(byte)
                    sys.stdout.buffer.flush()
        except BaseException:
            capture.terminate()
            raise
    if capture.returncode:
        raise RuntimeError(f"OpenOCD exited with status {capture.returncode}. See {raw_path}")
    if not (re.search(rb"^Linux .*7\.4\.0 .*riscv32 GNU/Linux\r?$", received, re.MULTILINE)
            and b"BusyBox ROMFS ready" in received
            and re.search(rb"^# ", received, re.MULTILINE)):
        raise RuntimeError(f"Boot markers missing from {console_path}. See {raw_path}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("--openocd", default="openocd")
    parser.add_argument("--seconds", type=int, default=1200)
    args = parser.parse_args()
    if args.seconds <= 0:
        parser.error("--seconds must be positive")

    build = args.build.resolve()
    images = []
    for name, address, limit in IMAGES:
        image = (build / name).read_bytes()
        if not image or len(image) > limit:
            raise ValueError(f"{name} needs 1 to {limit} bytes")
        images.append((name, address, image + bytes(-len(image) % 4)))
    netlist = (build / "stage-routed.json").read_text()
    linux = build / "linux.fs"
    if linux.stat().st_size == 0:
        raise ValueError(f"Empty bitstream: {linux}")
    subprocess.run([args.openocd, "--version"], check=True, timeout=10)

    with (build / "upload.log").open("w") as log, \
            tempfile.TemporaryDirectory(prefix="chunks-", dir=build) as directory:
        for name, address, image in images:
            print(f"Writing and verifying {name} ({len(image):,} bytes)", flush=True)
            upload(name, address, image, netlist, Path(directory), args.openocd, log)

    print("Starting Linux. The console may take several minutes to reach BusyBox.", flush=True)
    (build / "boot-load.log").write_bytes(load_sram(linux))
    capture_console(build, args.openocd, args.seconds)
    print(f"\nLinux and BusyBox are up. Console log: {build / 'boot.log'}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
