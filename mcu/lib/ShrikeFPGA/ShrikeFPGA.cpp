#include "ShrikeFPGA.h"

#include <LittleFS.h>
#include <SPI.h>

ShrikeFPGA::ShrikeFPGA(Pins pins, uint32_t spi_hz) : pins_(pins), spi_hz_(spi_hz) {}

void ShrikeFPGA::begin() {
    pinMode(pins_.cs, OUTPUT);
    pinMode(pins_.en, OUTPUT);
    pinMode(pins_.pwr, OUTPUT);
    digitalWrite(pins_.cs, HIGH);
    digitalWrite(pins_.en, HIGH);
    digitalWrite(pins_.pwr, LOW);

    // CS is driven by hand above: it frames the whole bitstream, not each transfer.
    SPI.setRX(pins_.miso);
    SPI.setSCK(pins_.sck);
    SPI.setTX(pins_.mosi);
    SPI.begin();
}

void ShrikeFPGA::reset() {
    digitalWrite(pins_.cs, LOW);
    digitalWrite(pins_.en, HIGH);
    digitalWrite(pins_.pwr, LOW);
}

// Reset, then select the FPGA for the bitstream. The delays are the ones
// Vicharak's loader uses.
void ShrikeFPGA::start() {
    reset();
    delay(100);
    digitalWrite(pins_.pwr, HIGH);
    delay(600);
    digitalWrite(pins_.cs, HIGH);
    delayMicroseconds(2000);
    digitalWrite(pins_.cs, LOW);
    SPI.beginTransaction(SPISettings(spi_hz_, MSBFIRST, SPI_MODE0));
}

void ShrikeFPGA::finish() {
    SPI.endTransaction();
    digitalWrite(pins_.cs, HIGH);
    delay(100);
}

bool ShrikeFPGA::load(const char *path) {
    if (!LittleFS.begin()) {
        error_ = "cannot mount LittleFS";
        return false;
    }
    File f = LittleFS.open(path, "r");
    if (!f) {
        error_ = "no such bitstream file";
        return false;
    }
    if (f.size() != BITSTREAM_SIZE) {
        f.close();
        error_ = "the bitstream file is not 46408 bytes";
        return false;
    }

    unsigned long t0 = millis();
    start();
    uint8_t buf[1024];
    size_t sent = 0;
    while (sent < BITSTREAM_SIZE) {
        size_t n = f.read(buf, sizeof buf);
        if (n == 0)
            break;
        SPI.transfer(buf, n);
        sent += n;
    }
    finish();
    f.close();
    load_ms_ = millis() - t0;
    if (sent != BITSTREAM_SIZE) {
        error_ = "reading the bitstream file failed";
        return false;
    }
    error_ = "";
    return true;
}

bool ShrikeFPGA::load(const uint8_t *data, size_t len) {
    if (len != BITSTREAM_SIZE) {
        error_ = "the bitstream is not 46408 bytes";
        return false;
    }
    unsigned long t0 = millis();
    start();
    uint8_t buf[1024];
    for (size_t sent = 0; sent < len; sent += sizeof buf) {
        size_t n = min(sizeof buf, len - sent);
        memcpy(buf, data + sent, n);
        SPI.transfer(buf, n);
    }
    finish();
    load_ms_ = millis() - t0;
    error_ = "";
    return true;
}
