// This testbench creates a 50 MHz clock, like the FPGA's on-chip clock, and sets
// TICKS to 9, so the LED changes every 10 cycles (200 ns), instead of once a second.
// The signals are recorded so we can inspect them with the waveform viewer.
//
// To run this: make sim SRC=fpga/examples/blink/blink.v

`timescale 1ns / 1ps

module blink_tb;
    reg  clk = 1'b0;
    wire led, clk_en;

    // 50 MHz: 20 ns per cycle
    always #10 clk = ~clk;

    blink #(.TICKS(9)) dut (
        .clk(clk),
        .led(led),
        .clk_en(clk_en)
    );

    // Check that the LED toggles every 10 cycles, then end the simulation.
    integer n;
    initial begin
        for (n = 1; n <= 4; n = n + 1) begin
            repeat (10) @(posedge clk);
            #1;
            if (led !== n[0]) begin
                $display("FAIL: led is %b after %0d cycles", led, 10 * n);
                $finish;
            end
        end
        $display("PASS: led toggles every 10 cycles");
        $finish;
    end
endmodule
