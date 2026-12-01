#include <Arduino.h>
#include <ShrikeFPGA.h>

// The bitstream is placed in LittleFS by `make fs` (produced by the FPGA flow).
static constexpr const char *FPGA_BITSTREAM_PATH = "/bitstream_spi.bin";

ShrikeFPGA fpga;

// What setup() did, reported by loop() to whoever opens the serial port.
static String status = "FPGA not configured";

void setup() {
    Serial.begin(115200);

    // No waiting for a serial host: without one (no USB, or no monitor open)
    // that would delay the FPGA or hang. loop() reports the result instead.
    fpga.begin();
    if (fpga.load(FPGA_BITSTREAM_PATH))
        status = "FPGA configured (" + String(fpga.loadTimeMs()) + " ms).";
    else
        status = "FPGA not configured: " + String(fpga.error());
}

void loop() {
    // The FPGA runs on its own after configuration. Report the status each
    // time a host opens the serial port, so `make monitor` always shows it.
    static bool connected = false;
    if (Serial && !connected)
        Serial.println(status);
    connected = Serial;
    delay(50);
}
