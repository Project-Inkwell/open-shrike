#pragma once
// Loads a bitstream into the Shrike Lite's FPGA (the SLG47910) from the RP2040, over SPI.
//
//     ShrikeFPGA fpga;
//     fpga.begin();                                  // the FPGA held in reset
//     if (!fpga.load("/bitstream_spi.bin"))          // from LittleFS
//         Serial.println(fpga.error());
//
// The bitstream is the flow's bitstream_spi.bin (46,408 bytes).

#include <Arduino.h>

// The RP2040 pins the FPGA is wired to on the Shrike Lite.
struct ShrikeFPGAPins {
    uint8_t en = 13;   // the FPGA's nSLEEP
    uint8_t pwr = 12;  // the FPGA's nRST
    uint8_t cs = 1;    // SPI (spi0)
    uint8_t sck = 2;
    uint8_t mosi = 3;
    uint8_t miso = 0;
};

class ShrikeFPGA {
public:
    static constexpr size_t BITSTREAM_SIZE = 46408;
    using Pins = ShrikeFPGAPins;

    explicit ShrikeFPGA(Pins pins = Pins(), uint32_t spi_hz = 1600000);

    // Sets up the pins and SPI, and holds the FPGA in reset.
    void begin();

    // Resets the FPGA and loads a bitstream: from a LittleFS file, or from memory.
    // On failure, error() says why.
    bool load(const char *path);
    bool load(const uint8_t *data, size_t len);

    // Holds the FPGA in reset (nRST low). nSLEEP stays high: pulling both low
    // together leaves the BRAM reading 0 after a reload.
    void reset();

    const char *error() const { return error_; }
    unsigned long loadTimeMs() const { return load_ms_; }

private:
    void start();
    void finish();

    Pins pins_;
    uint32_t spi_hz_;
    const char *error_ = "";
    unsigned long load_ms_ = 0;
};
