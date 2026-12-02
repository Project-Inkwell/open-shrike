// Testbench for jtag.v: plays the RP2040 (an SPI master at 4 MHz) and a JTAG target with a
// one-bit bypass register, so TDO is TDI delayed by one TCK cycle.
// TCK_DIV is 2, so the shifts are quick to simulate.
//
// To run this: make sim SRC=fpga/examples/jtag/jtag.v

`timescale 1ns / 1ps

module jtag_tb;
    reg clk = 1'b0;
    always #10 clk = ~clk;      // 50 MHz

    reg  sck = 1'b0, cs = 1'b1, mosi = 1'b0;
    wire miso, tck, tms, tdi, led, clk_en;

    // The JTAG target: TDI goes into a one-bit register on the rising TCK edge and comes
    // out on TDO at the falling edge. The TMS bits it sees are kept too, to check them.
    reg bypass = 1'b0, tdo = 1'b0;
    reg [7:0] seen_tms = 8'd0;
    always @(posedge tck) begin
        bypass   <= tdi;
        seen_tms <= {tms, seen_tms[7:1]};
    end
    always @(negedge tck) tdo <= bypass;

    jtag #(.TCK_DIV(2)) dut (
        .clk(clk), .clk_en(clk_en),
        .spi_sck(sck), .spi_cs(cs), .spi_mosi(mosi), .spi_miso(miso),
        .tck(tck), .tms(tms), .tdi(tdi), .tdo(tdo),
        .led(led)
    );

    // one SPI byte, mode 0, MSB first, 4 MHz
    task spi_byte(input [7:0] out, output [7:0] in);
        integer i;
        begin
            for (i = 7; i >= 0; i = i - 1) begin
                mosi = out[i];
                #125 sck = 1'b1; in[i] = miso;
                #125 sck = 1'b0;
            end
        end
    endtask

    // one command, as the firmware sends it
    reg [7:0] status, tdo_bits, unused;
    task command(input [3:0] n, input [7:0] tms_bits, input [7:0] tdi_bits);
        begin
            cs = 1'b0; #200;
            spi_byte({4'd0, n}, status);
            spi_byte(tms_bits, tdo_bits);
            spi_byte(tdi_bits, unused);
            #200 cs = 1'b1; #200;
        end
    endtask

    // a command, sent again for as long as the FPGA is busy
    task shift(input [3:0] n, input [7:0] tms_bits, input [7:0] tdi_bits);
        begin
            command(n, tms_bits, tdi_bits);
            while (status == 8'h4B)
                command(n, tms_bits, tdi_bits);
            if (status != 8'h4A) begin
                $display("FAIL: status is %h, not 4A", status);
                $finish;
            end
        end
    endtask

    task expect_tdo(input [7:0] want);
        if (tdo_bits !== want) begin
            $display("FAIL: tdo is %h, expected %h", tdo_bits, want);
            $finish;
        end
    endtask

    initial begin
        #500;
        shift(0, 8'h00, 8'h00);     // nothing to shift: only the status
        expect_tdo(8'h00);

        // 8 bits: TDI 0xA5 comes back one bit later, 0x4A
        shift(8, 8'h3C, 8'hA5);
        shift(0, 8'h00, 8'h00);
        expect_tdo(8'h4A);
        if (seen_tms !== 8'h3C) begin
            $display("FAIL: the target saw TMS %h, not 3C", seen_tms);
            $finish;
        end

        // 3 bits: TDI 110 after the last bit of 0xA5 (a 1) comes back as 101
        shift(3, 8'h05, 8'h06);
        shift(0, 8'h00, 8'h00);
        expect_tdo(8'h05);
        if (seen_tms[7:5] !== 3'b101) begin
            $display("FAIL: the target saw TMS %b, not 101", seen_tms[7:5]);
            $finish;
        end

        $display("PASS: the FPGA shifts JTAG bits and returns TDO");
        $finish;
    end
endmodule
