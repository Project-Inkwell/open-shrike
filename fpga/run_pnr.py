#!/usr/bin/env python3
"""Headless runner for the Renesas ForgeFPGA place-and-route engine (eda-placer).

Invokes the vendor PnR + bitstream generator directly, bypassing the Go Configure
Software Hub GUI. The GUI launches eda-placer with two opaque arguments; the second
is a compressed, length-prefixed table of PnR flags. build_blob() reconstructs it.

    usage: run_pnr.py <netlist.edif> <io_spec_in.txt> <out-dir>
                      [--fp FP] [--placer DIR] [--max-cpu N]
"""
import argparse
import base64
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_FP = HERE / "chip" / "FPGA1K_1x1.fp"
DEFAULT_PLACER_DIR = os.environ.get(
    "EFLX_COMPILER_INSTALL",
    "/usr/local/go-configure-sw-hub/bin/external/eda-placer/v23",
)
PLACER_ID = "65235"  # session id; any constant works


def build_blob(flags):
    """base64( u32_be(payload_len) + zlib(payload) ).

    payload = u32_be(2*num_flags)
              + per flag: u32_be(len("-key")) + u32_be(len(value))
              + concatenated  -key1value1-key2value2...   (UTF-8)
    """
    header = struct.pack(">I", 2 * len(flags))
    for key, val in flags:
        header += struct.pack(">II", len(f"-{key}"), len(val))
    text = "".join(f"-{key}{val}" for key, val in flags)
    payload = header + text.encode()
    return base64.b64encode(struct.pack(">I", len(payload)) + zlib.compress(payload)).decode()


def flags_for(edif, fp, io, max_cpu):
    """The standard GUI-default PnR flag set."""
    return [
        ("edif", edif),
        ("fp", fp),
        ("ENABLE_BITSTREAM_OUTPUT_AXI", "1"),
        ("ENABLE_BITSTREAM_OUTPUT_AXI_CRC", "0"),
        ("ENABLE_HIGH_DENSITY_PACKING", "1"),
        ("ENABLE_HIGH_DENSITY_IO_PACKING", "0"),
        ("CLK_CONCURRENT_OPT", "1"),
        ("PLACE_AND_TRIAL_ROUTE", "0"),
        ("PNR_TRIAL_ITER_TOTAL", "20"),
        ("MAX_ROUTE_ITER", "300"),
        ("MAX_CPU", str(max_cpu)),
        ("TIMING_ANALYSIS_CORNER", "0"),
        ("io", io),
    ]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("edif", help="EDIF netlist from Yosys")
    ap.add_argument("io", help="io_spec_in.txt pin assignments")
    ap.add_argument("outdir", help="directory to collect outputs into")
    ap.add_argument("--fp", default=str(DEFAULT_FP), help="FPGA1K_1x1.fp floorplan (chip-constant, bundled)")
    ap.add_argument("--placer", default=DEFAULT_PLACER_DIR, help="dir containing the eda-placer binary")
    ap.add_argument("--max-cpu", type=int, default=os.cpu_count() or 4)
    a = ap.parse_args()

    placer = Path(a.placer) / "eda-placer"
    if not placer.exists():
        sys.exit(
            f"eda-placer not found at {placer}\n"
            "Point --placer (or $EFLX_COMPILER_INSTALL) at the directory containing it.\n"
            "It ships inside the Renesas Go Configure Software Hub install."
        )

    flags = flags_for(
        str(Path(a.edif).resolve()),
        str(Path(a.fp).resolve()),
        str(Path(a.io).resolve()),
        a.max_cpu,
    )
    blob = build_blob(flags)

    # eda-placer writes its outputs into the current working directory.
    work = Path(tempfile.mkdtemp(prefix="forgefpga_pnr_"))
    env = dict(os.environ, EFLX_COMPILER_INSTALL=str(placer.parent))
    proc = subprocess.run([str(placer), "FPGA_DATA", blob, PLACER_ID], cwd=work, env=env)
    if proc.returncode != 0:
        sys.exit(f"eda-placer failed (exit {proc.returncode}); work dir kept at {work}")

    out = Path(a.outdir)
    out.mkdir(parents=True, exist_ok=True)
    for f in sorted(work.iterdir()):
        dst = out / f.name
        if f.is_dir():
            shutil.copytree(f, dst, dirs_exist_ok=True)
        else:
            shutil.copy2(f, dst)
    shutil.rmtree(work, ignore_errors=True)

    bits = sorted(p.name for p in out.glob("*bitstream*.bin"))
    print(f"\nPnR done -> {out}/")
    print("  bitstreams: " + (", ".join(bits) if bits else "(none found - check *.log)"))


if __name__ == "__main__":
    main()
