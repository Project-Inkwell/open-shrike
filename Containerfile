# The open toolchain for the SLG47910 in one image: Yosys, nextpnr-himbaechel
# with the slg47910 uarch (nextpnr/, its chipdb built from the database in
# db/), Python for the bitstream tools (fpga/tools/, run from the checkout) and
# PlatformIO for the RP2040's firmware.
#
#   make image        (podman build -t localhost/shrike-starter -f Containerfile .)
#
# fpga/flow.sh runs the toolchain in it. distrobox can enter it too: see the
# README.
FROM docker.io/library/ubuntu:24.04@sha256:496754492fb28b4d3049432f2ca787449331e23fb14f0dd3fffea86bf5a93eb4

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build git ca-certificates make python3 python3-pip yosys \
        libboost-dev libboost-filesystem-dev libboost-program-options-dev \
        libboost-thread-dev libboost-iostreams-dev libeigen3-dev \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install --no-cache-dir --break-system-packages platformio

COPY nextpnr /src/nextpnr
COPY db/slg47910 /src/forgefpga/slg47910
RUN cmake -S /src/nextpnr -B /src/build -G Ninja -DARCH=himbaechel -DHIMBAECHEL_UARCH=slg47910 \
        -DHIMBAECHEL_SLG47910_DB=/src/forgefpga -DBUILD_PYTHON=OFF -DBUILD_GUI=OFF -DCMAKE_BUILD_TYPE=Release \
    && cmake --build /src/build \
    && cmake --install /src/build \
    && rm -rf /src

WORKDIR /work
