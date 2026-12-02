// Firmware for the JTAG example: a Xilinx Virtual Cable (XVC 1.0) server on the USB serial
// port, which hands the JTAG shifting to the FPGA (jtag.v) over the SPI link.
//
// The host side, with socat bridging TCP to the serial port:
//     socat TCP-LISTEN:2542,reuseaddr,fork FILE:/dev/ttyACM0,raw,echo=0
//     openFPGALoader -c xvc-client --ip 127.0.0.1 --port 2542 --detect
//
// The serial port carries XVC only, so this firmware prints nothing. The RP2040's LED says
// how it went: on when the FPGA is loaded and answers, blinking when it is not.
#include <Arduino.h>
#include <SPI.h>
#include <ShrikeFPGA.h>

static constexpr const char *FPGA_BITSTREAM_PATH = "/bitstream_spi.bin";
static constexpr uint8_t MCU_LED = 4;
static constexpr uint32_t SPI_HZ = 4000000;      // jtag.v samples SCK at 50 MHz: keep it under 10 MHz
static constexpr uint32_t TCK_PERIOD_NS = 1000;  // 50 MHz / (2 * TCK_DIV), TCK_DIV = 25 in jtag.v
static constexpr size_t MAX_BYTES = 2048;        // per TMS or TDI vector of a shift

static constexpr uint8_t FPGA_READY = 0x4A, FPGA_BUSY = 0x4B;

ShrikeFPGA fpga;
static const ShrikeFPGA::Pins pins{};
static bool fpga_ok = false;

static uint8_t tms[MAX_BYTES], tdi[MAX_BYTES], tdo[MAX_BYTES];

// One command to the FPGA: clock n (0 to 8) bits out of tms and tdi. Returns the TDO bits of
// the shift before; sends the command again while the FPGA is busy.
static uint8_t fpga_shift(uint8_t n, uint8_t tms_bits, uint8_t tdi_bits) {
    for (int tries = 0; tries < 10000; tries++) {
        uint8_t buf[3] = {n, tms_bits, tdi_bits};
        SPI.beginTransaction(SPISettings(SPI_HZ, MSBFIRST, SPI_MODE0));
        digitalWrite(pins.cs, LOW);
        SPI.transfer(buf, sizeof buf);
        digitalWrite(pins.cs, HIGH);
        SPI.endTransaction();
        if (buf[0] == FPGA_READY)
            return buf[1];
        if (buf[0] != FPGA_BUSY)
            break;  // no FPGA answering
    }
    fpga_ok = false;
    return 0;
}

// Reads exactly len bytes from the host; false if it stopped sending.
static bool read_exact(uint8_t *buf, size_t len) {
    return Serial.readBytes(buf, len) == len;
}

static uint32_t read_u32(bool &ok) {
    uint8_t b[4];
    ok = read_exact(b, 4);
    return b[0] | b[1] << 8 | b[2] << 16 | (uint32_t)b[3] << 24;
}

// The XVC commands: getinfo:, settck:<period>, shift:<bits><tms><tdi>
static void handle_command() {
    char cmd[8];
    size_t len = Serial.readBytesUntil(':', cmd, sizeof cmd);
    bool ok;

    if (len == 7 && !memcmp(cmd, "getinfo", 7)) {
        Serial.print("xvcServer_v1.0:");
        Serial.print(MAX_BYTES);
        Serial.print("\n");
    } else if (len == 6 && !memcmp(cmd, "settck", 6)) {
        read_u32(ok);  // TCK is fixed in jtag.v: answer with the period it runs at
        uint32_t p = TCK_PERIOD_NS;
        uint8_t b[4] = {uint8_t(p), uint8_t(p >> 8), uint8_t(p >> 16), uint8_t(p >> 24)};
        if (ok)
            Serial.write(b, 4);
    } else if (len == 5 && !memcmp(cmd, "shift", 5)) {
        uint32_t bits = read_u32(ok);
        size_t bytes = (bits + 7) / 8;
        if (!ok || bytes > MAX_BYTES || !read_exact(tms, bytes) || !read_exact(tdi, bytes))
            return;
        // Each command returns the TDO of the one before, so a last empty one collects the
        // final byte.
        for (size_t i = 0; i < bytes; i++) {
            uint8_t n = i + 1 < bytes ? 8 : bits - 8 * i;
            uint8_t prev = fpga_shift(n, tms[i], tdi[i]);
            if (i > 0)
                tdo[i - 1] = prev;
        }
        if (bytes > 0)
            tdo[bytes - 1] = fpga_shift(0, 0, 0);
        Serial.write(tdo, bytes);
    }
}

void setup() {
    Serial.begin(115200);
    Serial.setTimeout(1000);
    pinMode(MCU_LED, OUTPUT);

    fpga.begin();
    if (fpga.load(FPGA_BITSTREAM_PATH)) {
        fpga_ok = true;
        fpga_shift(0, 0, 0);  // is it the JTAG design answering?
    }
}

void loop() {
    digitalWrite(MCU_LED, fpga_ok || (millis() / 100) % 2);
    if (Serial.available())
        handle_command();
}
