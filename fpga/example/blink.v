// Blink example for the SLG47910 (Vicharak Shrike Lite pin-out).
//
// IMPORTANT: every SLG47910 output pad needs its output-ENABLE driven, or the
// buffer stays off and the pad floats to a dim mid-level (a "dimly lit, never
// blinking" LED). So each driven pad gets a companion `*_en` output tied high.
// The clock input likewise needs `clk_en` asserted to enable the clock path.
module blink (
    input  wire clk,
    output wire LED,        // -> pad (31, 6)
    output wire LED_en,     // output-enable for the LED pad, same pad (31, 6)
    output wire clk_en      // clock-enable -> pad (0, 25)
);
    reg [31:0] counter = 32'd0;
    reg        led_status = 1'b0;

    assign LED_en = 1'b1;   // enable the LED output buffer
    assign clk_en = 1'b1;   // enable the clock

    always @(posedge clk) begin
        counter <= counter + 32'd1;
        if (counter == 32'd50_000_000) begin
            led_status <= ~led_status;
            counter    <= 32'd0;
        end
    end

    assign LED = led_status;
endmodule
