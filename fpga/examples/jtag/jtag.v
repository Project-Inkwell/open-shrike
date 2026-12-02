// A JTAG adapter: the RP2040 talks to the host over USB, the FPGA does the JTAG
//
// The RP2040 (firmware in mcu/main.cpp, next to this file) sends JTAG work to the FPGA over
// the SPI link that also loads the bitstream. Each SPI transfer (CS low, 3 bytes, CS high) is one
// command, mode 0, MSB first:
//
//   RP2040 sends:     n (0 to 8)   tms          tdi
//   FPGA answers:     status       tdo          0
//
//   n, tms, tdi   clock n TCK cycles; bit 0 of tms and tdi goes out first. n = 0 does nothing,
//                 which reads the status and tdo without starting a shift.
//   status        0x4A ready, 0x4B busy. If the FPGA was busy, it ignores the command and the
//                 RP2040 sends it again. Any other value: no FPGA (or no bitstream) is answering.
//   tdo           the TDO bits of the last finished shift, bit 0 first, like tms and tdi
//
// TCK runs at 50 MHz / (2 * TCK_DIV): 1 MHz by default. TMS and TDI change while TCK is low,
// and TDO is read as TCK rises.
module jtag #(
    parameter integer TCK_DIV = 25
) (
    input  wire clk,       // the 50 MHz on-chip oscillator
    output wire clk_en,

    // the SPI link to the RP2040 (the FPGA is the target)
    input  wire spi_sck,
    input  wire spi_cs,    // active low
    input  wire spi_mosi,
    output wire spi_miso,

    // JTAG, to the chip being debugged or programmed
    output reg  tck = 1'b0,
    output reg  tms = 1'b1,
    output reg  tdi = 1'b1,
    input  wire tdo,

    output wire led        // on while JTAG is in use
);
    assign clk_en = 1'b1;

    // ---- SPI target ----
    // SCK and CS are sampled with the 50 MHz clock, so SCK must stay under about 10 MHz.
    reg [2:0] sck_s = 3'b000;
    reg [2:0] cs_s  = 3'b111;
    always @(posedge clk) begin
        sck_s <= {sck_s[1:0], spi_sck};
        cs_s  <= {cs_s[1:0], spi_cs};
    end
    wire sck_rise = sck_s[2:1] == 2'b01;
    wire sck_fall = sck_s[2:1] == 2'b10;
    wire cs_fall  = cs_s[2:1] == 2'b10;
    wire selected = !cs_s[1];

    reg       busy = 1'b0;
    reg [7:0] tdo_bits = 8'd0;

    reg [2:0] bit_cnt = 3'd0;    // bits of the current byte
    reg [1:0] byte_cnt = 2'd0;   // bytes of the current command
    reg [6:0] rx = 7'd0;
    reg [7:0] tx = 8'd0;
    reg       accept = 1'b0;     // the FPGA was ready when CS fell
    reg       cmd_go = 1'b0;     // n is not 0
    reg [2:0] cmd_left = 3'd0;   // n - 1, at most 7
    reg [7:0] cmd_tms = 8'd0;
    wire [7:0] rx_byte = {rx, spi_mosi};

    // set for one cycle when the last byte of a command with n > 0 arrived and the FPGA takes it
    reg       start = 1'b0;
    reg [7:0] cmd_tdi = 8'd0;

    assign spi_miso = tx[7];

    always @(posedge clk) begin
        start <= 1'b0;
        if (cs_fall) begin
            bit_cnt  <= 3'd0;
            byte_cnt <= 2'd0;
            accept   <= !busy;
            tx       <= {7'b0100101, busy};      // 0x4A ready, 0x4B busy
        end else if (selected) begin
            if (sck_rise) begin
                rx      <= rx_byte[6:0];
                bit_cnt <= bit_cnt + 3'd1;
                if (bit_cnt == 3'd7) begin
                    if (byte_cnt != 2'd3)
                        byte_cnt <= byte_cnt + 2'd1;
                    case (byte_cnt)
                        2'd0: begin
                            cmd_go   <= rx_byte[3:0] != 4'd0;
                            cmd_left <= rx_byte[3] ? 3'd7 : rx_byte[2:0] - 3'd1;
                        end
                        2'd1: cmd_tms <= rx_byte;
                        2'd2: begin
                            cmd_tdi <= rx_byte;
                            start   <= accept && cmd_go;
                        end
                        default: ;
                    endcase
                end
            end
            if (sck_fall)
                tx <= bit_cnt != 3'd0 ? tx << 1 : byte_cnt == 2'd1 ? tdo_bits : 8'd0;
        end
    end

    // ---- JTAG engine ----
    // tick comes every TCK_DIV cycles, the first one TCK_DIV cycles after a shift starts:
    // each tick is one half of a TCK cycle.
    reg [7:0] div = 8'd0;
    reg       tick = 1'b0;
    always @(posedge clk) begin
        div  <= start || div == 8'd0 ? TCK_DIV - 1 : div - 8'd1;
        tick <= !start && div == 8'd0;
    end

    reg [2:0] bit_idx = 3'd0;    // the bit being shifted
    reg [2:0] left = 3'd0;       // the bits after it
    reg [6:0] tms_next = 7'd0;   // the bits after it, bit 0 next
    reg [6:0] tdi_next = 7'd0;

    always @(posedge clk) begin
        if (start) begin
            busy     <= 1'b1;
            tms      <= cmd_tms[0];
            tdi      <= cmd_tdi[0];
            tms_next <= cmd_tms[7:1];
            tdi_next <= cmd_tdi[7:1];
            left     <= cmd_left;
            bit_idx  <= 3'd0;
            tdo_bits <= 8'd0;
        end else if (busy && tick) begin
            if (!tck) begin
                // rising edge: the target reads TMS and TDI, we read TDO
                tck <= 1'b1;
                tdo_bits[bit_idx] <= tdo;
            end else begin
                // falling edge: on to the next bit
                tck <= 1'b0;
                if (left == 3'd0) begin
                    busy <= 1'b0;
                end else begin
                    left     <= left - 3'd1;
                    bit_idx  <= bit_idx + 3'd1;
                    tms      <= tms_next[0];
                    tdi      <= tdi_next[0];
                    tms_next <= tms_next >> 1;
                    tdi_next <= tdi_next >> 1;
                end
            end
        end
    end

    // ---- LED: stays on for about 40 ms after each shift ----
    reg [21:0] led_cnt = 22'h200000;
    always @(posedge clk)
        if (busy)
            led_cnt <= 22'd0;
        else if (!led_cnt[21])
            led_cnt <= led_cnt + 22'd1;
    assign led = !led_cnt[21];
endmodule
