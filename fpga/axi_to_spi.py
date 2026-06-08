#!/usr/bin/env python3
"""Frame eda-placer's AXI log into the SLG47910 flashable SPI bitstream.

This is the headless equivalent of the Go Configure GUI's "Generate Bitstream"
step. That step is NOT in eda-placer (the placer only writes EFLX_bitstream.bin
and the AXI log) and has no CLI - it lives inside the GP6 GUI binary
(FPGA::BitstreamGenerationController). This reproduces its MCU output exactly:
verified byte-identical to the vendor's FPGA_bitstream_MCU.bin across 8 vendor
builds, so the file written here equals what the GUI would emit.

The frame is the SLG47910's SPI bootloader format (chip-defined): a settling
preamble, a sync word, a fixed header, then the AXI words stored little-endian.
No reverse-engineered permutation is involved - the AXI log is already in SPI
order.

    usage: axi_to_spi.py <EFLX_bitstream_AXI.log> -o <bitstream_spi.bin>
"""
import argparse
import struct
import sys
from pathlib import Path

PREAMBLE_ZEROS = 1280            # SPI settling preamble
SYNC_WORD = 0xAA22FF11           # config-stream sync word (sent big-endian)
FIXED_HEADER = bytes([
    0x00, 0x00, 0x00, 0x00,
    0x22, 0x22, 0x22, 0x22,
    0x22, 0x22, 0x22, 0x22,
    0x22, 0x22, 0x00, 0x00,
    0x03, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00,
])
EXPECTED_AXI_WORDS = 11264
TOTAL_BYTES = 46408              # preamble + sync + header + payload + pad


def parse_axi_log(path):
    words = []
    for line in Path(path).read_text().splitlines():
        line = line.strip()
        if len(line) == 8 and not line.startswith("#"):
            try:
                words.append(int(line, 16))
            except ValueError:
                pass
    return words


def build_spi(axi_words):
    out = bytearray()
    out += bytes(PREAMBLE_ZEROS)
    out += struct.pack(">I", SYNC_WORD)
    out += FIXED_HEADER
    for w in axi_words:
        out += struct.pack("<I", w)          # AXI word stored little-endian
    if len(out) < TOTAL_BYTES:
        out += bytes(TOTAL_BYTES - len(out))
    return bytes(out[:TOTAL_BYTES])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("axi_log", help="EFLX_bitstream_AXI.log from eda-placer")
    ap.add_argument("-o", "--output", required=True, help="flashable .bin to write")
    a = ap.parse_args()

    words = parse_axi_log(a.axi_log)
    if len(words) != EXPECTED_AXI_WORDS:
        print(f"warning: expected {EXPECTED_AXI_WORDS} AXI words, got {len(words)}", file=sys.stderr)
    Path(a.output).write_bytes(build_spi(words))
    print(f"wrote {a.output}  ({len(words)} AXI words, {TOTAL_BYTES} bytes)")


if __name__ == "__main__":
    main()
