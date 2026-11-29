// Breathe: the Shrike Lite's LED fades in and out, about once in 1.3 s.
//
// An 8-bit PWM at 195 kHz sets the LED's brightness, and a slower count
// sweeps that brightness up and down. clk_en holds the on-chip oscillator on
// (see blink.v).
module breathe (
    input  wire clk,
    output wire LED,
    output wire clk_en
);
    reg [25:0] t = 26'd0;
    reg [7:0]  pwm = 8'd0;

    assign clk_en = 1'b1;

    always @(posedge clk) begin
        t   <= t + 26'd1;
        pwm <= pwm + 8'd1;
    end

    // Up for one half of the sweep, down for the other.
    wire [7:0] level = t[25] ? ~t[24:17] : t[24:17];

    assign LED = pwm < level;
endmodule
