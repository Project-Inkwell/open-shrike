#include <Arduino.h>
#include <Shrike.h>

// The bitstream is placed in LittleFS by `make fs` (produced by the FPGA flow).
static constexpr const char *FPGA_BITSTREAM_PATH = "/bitstream_spi.bin";

ShrikeFlash fpga;

void setup() {
    Serial.begin(115200);

    if (!fpga.begin()) {
        Serial.println("FPGA init failed");
        return;
    }

    fpga.listFiles();

    if (!fpga.flash(FPGA_BITSTREAM_PATH)) {
        Serial.println("FPGA flash failed");
        return;
    }

    fpga.printStats();
    Serial.println("FPGA configured.");
}

void loop() {
    // The FPGA runs on its own after configuration; nothing to do here.
}
