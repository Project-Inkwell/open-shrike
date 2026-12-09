// Fades the LED in and out, about once every 1.3 seconds
//
// An 8-bit PWM at 195 kHz sets the LED's brightness, and a slower counter sweeps
// the brightness up and down. clk_en enables the on-chip oscillator, so it is held at 1.
module breathe (
    input  wire clk,
    output wire led,
    output wire clk_en
);
    reg [25:0] t = 26'd0;
    reg [7:0]  pwm = 8'd0;

    assign clk_en = 1'b1;

    always @(posedge clk) begin
        t   <= t + 26'd1;
        pwm <= pwm + 8'd1;
    end

    // Brightness goes up for the first half of the sweep, down for the second
    wire [7:0] level = t[25] ? ~t[24:17] : t[24:17];

    assign led = pwm < level;
endmodule
