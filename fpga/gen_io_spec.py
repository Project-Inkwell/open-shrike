#!/usr/bin/env python3
"""Generate eda-placer's io_spec_in.txt from a simple pins file + the chip IOB template.

pins file format (whitespace-separated, '#' starts a comment):

    clock <port> <side>      # the design clock input; side in W N E S
    in    <port> <x> <y>     # input  pad at physical IOB (x, y)
    out   <port> <x> <y>     # output pad at physical IOB (x, y)

(x, y) are the chip's physical IOB coordinates (both 0..31, on the IO ring).
Only coordinates present in chip/io_spec_template.txt are real pads; anything
else is rejected. Vector bits are named like  q[0]  (matches Yosys -pvector bra).

    usage: gen_io_spec.py <pins-file> <out io_spec_in.txt>
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
TEMPLATE = HERE / "chip" / "io_spec_template.txt"

IOB_RE = re.compile(r"EFLX_IOB chip_tile_x=\d+, chip_tile_y=\d+, chip_x=(\d+), chip_y=(\d+)")


def parse_pins(path):
    clocks, inputs, outputs = [], [], []
    for raw in Path(path).read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        f = line.split()
        kind = f[0].lower()
        if kind == "clock":
            port = f[1]
            side = (f[2] if len(f) > 2 else "W").upper()
            if side not in {"W", "N", "E", "S"}:
                sys.exit(f"pins: bad clock side {side!r} (use W/N/E/S): {line!r}")
            clocks.append((port, side))
        elif kind in {"in", "input"}:
            inputs.append((int(f[2]), int(f[3]), f[1]))
        elif kind in {"out", "output"}:
            outputs.append((int(f[2]), int(f[3]), f[1]))
        else:
            sys.exit(f"pins: unknown directive {kind!r}: {line!r}")
    return clocks, inputs, outputs


def build(clocks, inputs, outputs):
    ann = defaultdict(list)
    for x, y, name in inputs:
        ann[(x, y)].append(f"    Input=0, pin={name}")
    out_idx = defaultdict(int)
    for x, y, name in outputs:
        i = out_idx[(x, y)]
        ann[(x, y)].append(f"    Output={i}, pin={name}, output_delay=-1")
        out_idx[(x, y)] += 1

    lines = []
    for i, (name, side) in enumerate(clocks):
        lines.append(f"EFLX_CLK chip_tile_x=0, chip_tile_y=0, clk_side={side}")
        lines.append(f"    Input={i}, pin={name}")

    for line in TEMPLATE.read_text().splitlines():
        lines.append(line)
        m = IOB_RE.match(line)
        if m:
            lines.extend(ann.pop((int(m.group(1)), int(m.group(2))), []))

    if ann:
        bad = ", ".join(f"({x},{y})" for x, y in sorted(ann))
        sys.exit(f"pins: not valid IO pads on this chip: {bad}")
    return "\n".join(lines) + "\n"


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: gen_io_spec.py <pins-file> <out io_spec_in.txt>")
    clocks, inputs, outputs = parse_pins(sys.argv[1])
    Path(sys.argv[2]).write_text(build(clocks, inputs, outputs))
    print(f"wrote {sys.argv[2]}  ({len(inputs)} in, {len(outputs)} out, {len(clocks)} clk)")


if __name__ == "__main__":
    main()
