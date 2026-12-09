#include <Arduino.h>
#include <ShrikeFPGA.h>

// The bitstream is placed in LittleFS by `make fs`
static constexpr const char *FPGA_BITSTREAM_PATH = "/bitstream_spi.bin";

ShrikeFPGA fpga;

// FPGA configuration status from setup(), reported in loop() via serial.
static String status = "FPGA not configured";

void setup() {
    Serial.begin(115200);
    fpga.begin();
    
    if (fpga.load(FPGA_BITSTREAM_PATH)) {
        status = "FPGA configured (" + String(fpga.loadTimeMs()) + " ms).";
    } else {
        status = "FPGA not configured: " + String(fpga.error());    
    }
}

void loop() {
    // The FPGA runs on its own after configuration. Report the status each
    // time a host opens the serial port, so `make monitor` always shows it.
    static bool connected = false;
    if (Serial && !connected) Serial.println(status);
    connected = Serial;
    delay(50);
}
