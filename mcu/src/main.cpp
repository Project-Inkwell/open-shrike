#include <Arduino.h>
#include <Shrike.h>

// The bitstream is placed in LittleFS by `make fs` (produced by the FPGA flow).
static constexpr const char *FPGA_BITSTREAM_PATH = "/bitstream_spi.bin";

ShrikeFlash fpga;

// What setup() did, reported by loop() to whoever opens the serial port.
static const char *status = "FPGA not configured";
static bool mounted = false;
static bool configured = false;

void setup() {
    Serial.begin(115200);

    // No waiting for a serial host: without one (no USB, or no monitor open)
    // that would delay the FPGA or hang. loop() reports the result instead.
    if (!(mounted = fpga.begin())) {
        status = "FPGA init failed";
    } else if (!fpga.flash(FPGA_BITSTREAM_PATH)) {
        status = "FPGA flash failed";
    } else {
        configured = true;
        status = "FPGA configured.";
    }
}

void loop() {
    // The FPGA runs on its own after configuration. Report the status each
    // time a host opens the serial port, so `make monitor` always shows it.
    static bool connected = false;
    if (Serial && !connected) {
        if (mounted) fpga.listFiles();
        if (configured) fpga.printStats();
        Serial.println(status);
    }
    connected = Serial;
    delay(50);
}
