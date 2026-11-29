#!/usr/bin/env python3
"""The SPI bitstream the board's loader sends the chip as it is, from the
packer's MCU image: mcu_image.py <bitstream_mcu.bin> <bitstream_spi.bin>

The packer (packer/tools/pack.py) follows each block of its image -- the
header, then every row of 11 words -- with the block's check word (CRC-16, as
the vendor's placer computes it). The chip takes the image without them, as
GoConfigure writes it: a preamble of zeros, the sync word, the 36-byte header,
the 45056 bytes of the configuration, then 32 zero bytes (46408 in all). Each
check word is checked on the way: a wrong one stops here, with the block it
belongs to, and writes nothing.
"""
import struct
import sys

PREAMBLE, SYNC = 1280, 4
HEADER_WORDS, ROW_WORDS, ROWS = 9, 11, 1024
TRAILER = 32


def crc16(words):
    """CRC-16, polynomial 0xA2EB reflected (0xD745), initial 0, no final XOR,
    each word fed from bit 0 to bit 31 (packer/tools/pack.py's crc16)."""
    r = 0
    for w in words:
        for b in range(32):
            r ^= (w >> b) & 1
            r = (r >> 1) ^ 0xD745 if r & 1 else r >> 1
    return r


def main(src, dst):
    image = open(src, "rb").read()
    blocks = [HEADER_WORDS] + [ROW_WORDS] * ROWS
    expected = PREAMBLE + SYNC + 4 * sum(n + 1 for n in blocks)
    if len(image) != expected:
        sys.exit(f"{src}: {len(image)} bytes, not an MCU image with check words ({expected})")
    out = bytearray(image[:PREAMBLE + SYNC])
    at = PREAMBLE + SYNC
    for k, n in enumerate(blocks):
        *words, check = struct.unpack_from(f"<{n + 1}I", image, at)
        if crc16(words) != check:
            sys.exit(f"{src}: block {k} ({'the header' if k == 0 else f'row {k - 1}'}): check word {check:#x}, not {crc16(words):#x}")
        out += struct.pack(f"<{n}I", *words)
        at += 4 * (n + 1)
    open(dst, "wb").write(bytes(out) + bytes(TRAILER))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
