# Shrike starter dev image
#
# Contents:
#   - oss-cad-suite (Yosys + GHDL: Verilog/SystemVerilog/VHDL synthesis)
#   - Python 3 (the FPGA flow scripts; stdlib only)
#   - PlatformIO CLI (build + upload the RP2040 firmware)
#
# NOT included: the Renesas eda-placer binary. It is proprietary and cannot be
# redistributed. Install the Go Configure Software Hub yourself and make the
# binary available to the container, e.g.:
#
#   docker run --rm -it \
#     -v $(pwd):/work \
#     -v /usr/local/go-configure-sw-hub:/usr/local/go-configure-sw-hub:ro \
#     --device=/dev/ttyACM0 \
#     shrike-starter bash
#
# (--device is only needed for 'make flash' / 'make monitor' to reach the board.)
#
# Build:
#   docker build -t shrike-starter .

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    wget ca-certificates git make \
    python3 python3-pip python3-dev \
    && rm -rf /var/lib/apt/lists/*

# PlatformIO CLI for building/uploading the firmware.
RUN pip3 install --no-cache-dir --break-system-packages platformio

# oss-cad-suite: Yosys, GHDL, etc.
ARG OSS_CAD_DATE=2026-05-14
RUN OSS_CAD_COMPACT="$(echo "${OSS_CAD_DATE}" | tr -d '-')" && \
    wget -q \
        "https://github.com/YosysHQ/oss-cad-suite-build/releases/download/${OSS_CAD_DATE}/oss-cad-suite-linux-x64-${OSS_CAD_COMPACT}.tgz" \
        -O /tmp/oss-cad.tgz \
    && tar -C /opt -xzf /tmp/oss-cad.tgz \
    && rm /tmp/oss-cad.tgz

# System PATH first so python3/pip resolve to the apt versions; oss-cad-suite
# tools (yosys, ghdl, ...) are appended.
ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/oss-cad-suite/bin"

WORKDIR /work
