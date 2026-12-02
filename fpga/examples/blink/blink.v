// Toggles the LED once a second, using the 50 MHz on-chip oscillator
//
// clk_en enables the oscillator, so it is held at 1.
// The LED toggles every TICKS + 1 cycles. The testbench (blink_tb.v) sets TICKS to 9,
// so the simulation doesn't need 50 million cycles.
module blink #(
    parameter integer TICKS = 50_000_000
) (
    input  wire clk,
    output wire led,
    output wire clk_en
);
    reg [31:0] counter = 32'd0;
    reg        led_status = 1'b0;

    assign clk_en = 1'b1;

    always @(posedge clk) begin
        counter <= counter + 32'd1;
        if (counter == TICKS) begin
            led_status <= ~led_status;
            counter    <= 32'd0;
        end
    end

    assign led = led_status;
endmodule
