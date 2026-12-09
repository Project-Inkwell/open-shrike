// A JTAG adapter: the RP2040 talks to the host over USB (mcu/main.cpp), the FPGA does the JTAG.
//
// Each SPI transfer from the RP2040 is one command of 3 bytes (mode 0, MSB first):
//
//   RP2040 sends:   n (0 to 8)   tms   tdi
//   FPGA answers:   status       tdo   0
//
// The FPGA clocks n bits of tms and tdi out to the target, bit 0 first, and answers with the
// tdo bits of the shift before. status is 0x4A when the FPGA is ready, and 0x4B when it is busy
// and ignores the command.
module jtag #(
    parameter integer TCK_DIV = 5  // TCK = 50 MHz / (2 * TCK_DIV), TCK_DIV at least 2
) (
    input  wire clk,  // 50 MHz
    output wire clk_en,

    input  wire spi_sck,
    input  wire spi_cs,
    input  wire spi_mosi,
    output wire spi_miso,

    output reg  tck = 1'b0,
    output reg  tms = 1'b1,
    output reg  tdi = 1'b1,
    input  wire tdo,

    output wire led
);
    assign clk_en = 1'b1;

    // SPI
    reg [2:0] sck_s = 3'b000;
    reg [2:0] cs_s  = 3'b111;
    always @(posedge clk) begin
        sck_s <= {sck_s[1:0], spi_sck};
        cs_s  <= {cs_s[1:0], spi_cs};
    end
    wire sck_rise = sck_s[2:1] == 2'b01;
    wire sck_fall = sck_s[2:1] == 2'b10;
    wire cs_fall  = cs_s[2:1] == 2'b10;
    wire cs_rise  = cs_s[2:1] == 2'b01;

    reg        busy = 1'b0;
    reg        ready = 1'b0;
    reg [7:0]  tdo_bits = 8'd0;
    reg [23:0] rx = 24'd0;
    reg [23:0] tx = 24'd0;
    assign spi_miso = tx[23];

    always @(posedge clk) begin
        if (cs_fall) begin
            tx    <= {7'b0100101, busy, tdo_bits, 8'd0};
            ready <= !busy;
        end
        if (sck_rise)
            rx <= {rx[22:0], spi_mosi};
        if (sck_fall)
            tx <= tx << 1;
    end

    wire [3:0] n = rx[19:16];
    wire start = cs_rise && ready && n != 0;

    // JTAG: each bit takes 2 * TCK_DIV cycles. TMS and TDI change halfway through the low half
    // of TCK, away from its edges.
    reg [7:0] tms_bits = 8'd0;
    reg [7:0] tdi_bits = 8'd0;
    reg [2:0] last = 3'd0;
    reg [2:0] i = 3'd0;
    reg [7:0] t = 8'd0;

    always @(posedge clk) begin
        if (start) begin
            busy     <= 1'b1;
            tms_bits <= rx[15:8];
            tdi_bits <= rx[7:0];
            last     <= n - 4'd1;
            tdo_bits <= 8'd0;
            i        <= 3'd0;
            t        <= 8'd0;
        end else if (busy) begin
            t <= t + 8'd1;
            if (t == TCK_DIV / 2) begin
                tms <= tms_bits[i];
                tdi <= tdi_bits[i];
            end
            if (t == TCK_DIV) begin
                tck <= 1'b1;
                tdo_bits[i] <= tdo;
            end
            if (t == 2 * TCK_DIV - 1) begin
                tck <= 1'b0;
                t   <= 8'd0;
                i   <= i + 3'd1;
                if (i == last)
                    busy <= 1'b0;
            end
        end
    end

    // LED: on for about 40 ms after each shift
    reg [21:0] led_cnt = 22'h200000;
    always @(posedge clk)
        if (busy)
            led_cnt <= 22'd0;
        else if (!led_cnt[21])
            led_cnt <= led_cnt + 22'd1;
    assign led = !led_cnt[21];
endmodule
