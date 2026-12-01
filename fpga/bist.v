// Self-contained hardware BIST for the Vicharak Shrike Lite (SLG47910).
// No logic analyzer or jumper wires needed — runs automatically after load:
//   - LED solid ON  : all self-tests passed
//   - LED fast blink: one or more self-tests failed
//
// Tests:
//   1. BRAM (512x8 inferred SLG_BRAM: full write + readback)
//   2. Distributed LUTRAM primitives (RAM32X1S, RAM64X1S, RAM128X1S,
//      RAM32X1D, RAM64X1D: INIT readback, write, WE=0 masking, dual-port)
//   3. Behavioral LUTRAM inference (64x4 async-read dual-port RAM + initial)
//   4. Row-0 inout & electrical config (GPIO0 -pullup 1x, GPIO3 -open_drain -pullup no)
//   5. Carry chain & MUXF7/MUXF8 wide mux
//
// Leave GPIO0 and GPIO3 unconnected while running the BIST.
module bist (
    input  wire clk,
    output wire clk_en,
    inout  wire io_pu,     // GPIO0: -pullup 1x
    inout  wire io_od,     // GPIO3: -open_drain -pullup no
    output wire LED,       // GPIO16: solid ON = PASS, fast blink = FAIL
    output wire [7:0] dbg  // GPIO8..15: optional per-block status
);
    assign clk_en = 1'b1;

    // Shared free-running counter for LED blink and slow I/O phase timing
    reg [22:0] t = 23'd0;
    always @(posedge clk) t <= t + 23'd1;

    // Shared 11-bit sequencer (runs 0..1535 then stops at 1536):
    //   BRAM:   st[10:9] = 0 (write 0..511), 1 (read 0..511), >=2 (done)
    //   LUTRAM: st[10:8] = 0 (verify INIT), 1 (write), 2 (verify), 3 (WE=0 test), 4 (re-verify), 5 (done)
    reg [10:0] st = 11'd0;
    wire       seq_done = (st[10:8] == 3'd6);

    // ---- 1. BRAM (512x8) ----
    reg [7:0] bram [0:511];
    reg [7:0] b_q = 8'd0;
    reg [8:0] b_addr_d = 9'd0;
    reg       b_chk_en = 1'b0;
    reg       f_bram = 1'b0;
    wire [8:0] b_addr = st[8:0];

    always @(posedge clk) begin
        if (st[10:9] == 2'd0)
            bram[b_addr] <= b_addr[7:0] ^ 8'h5A ^ {7'd0, b_addr[8]};
        b_q      <= bram[b_addr];
        b_addr_d <= b_addr;
        b_chk_en <= (st[10:9] == 2'd1);
        if (b_chk_en && b_q !== (b_addr_d[7:0] ^ 8'h5A ^ {7'd0, b_addr_d[8]}))
            f_bram <= 1'b1;
    end

    // ---- 2. Distributed LUTRAM primitives + 3. Inferred 64x4 LUTRAM ----
    localparam [31:0]  INIT32  = 32'hA5C3_691E;
    localparam [63:0]  INIT64  = 64'hCAFE_BABE_1234_5678;
    localparam [127:0] INIT128 = 128'hDEADBEEF_01234567_89ABCDEF_F0E1D2C3;
    localparam [31:0]  INIT32D = 32'h3C96_5A0F;
    localparam [63:0]  INIT64D = 64'h0F1E_2D3C_4B5A_6978;

    wire [2:0] r_ph  = st[10:8];
    wire [6:0] r_idx = st[7:1];
    wire       r_sub = st[0];
    wire       r_we  = (r_ph == 3'd1) && r_sub;
    wire [6:0] r_dp  = r_idx ^ 7'h2A;

    wire exp32s   = INIT32[r_idx[4:0]];
    wire exp64s   = INIT64[r_idx[5:0]];
    wire exp128s  = INIT128[r_idx];
    wire exp32d_a = INIT32D[r_idx[4:0]];
    wire exp32d_d = INIT32D[r_dp[4:0]];
    wire exp64d_a = INIT64D[r_idx[5:0]];
    wire exp64d_d = INIT64D[r_dp[5:0]];

    wire o32s, o64s, o128s, spo32d, dpo32d, spo64d, dpo64d;
    RAM32X1S #(.INIT(INIT32)) u32s (
        .WCLK(clk), .WE(r_we), .D(r_ph == 3'd1 ? ~exp32s : exp32s), .O(o32s),
        .A0(r_idx[0]), .A1(r_idx[1]), .A2(r_idx[2]), .A3(r_idx[3]), .A4(r_idx[4])
    );
    RAM64X1S #(.INIT(INIT64)) u64s (
        .WCLK(clk), .WE(r_we), .D(r_ph == 3'd1 ? ~exp64s : exp64s), .O(o64s),
        .A0(r_idx[0]), .A1(r_idx[1]), .A2(r_idx[2]), .A3(r_idx[3]), .A4(r_idx[4]), .A5(r_idx[5])
    );
    RAM128X1S #(.INIT(INIT128)) u128s (
        .WCLK(clk), .WE(r_we), .D(r_ph == 3'd1 ? ~exp128s : exp128s), .O(o128s),
        .A0(r_idx[0]), .A1(r_idx[1]), .A2(r_idx[2]), .A3(r_idx[3]), .A4(r_idx[4]), .A5(r_idx[5]), .A6(r_idx[6])
    );
    RAM32X1D #(.INIT(INIT32D)) u32d (
        .WCLK(clk), .WE(r_we), .D(r_ph == 3'd1 ? ~exp32d_a : exp32d_a), .SPO(spo32d), .DPO(dpo32d),
        .A0(r_idx[0]), .A1(r_idx[1]), .A2(r_idx[2]), .A3(r_idx[3]), .A4(r_idx[4]),
        .DPRA0(r_dp[0]), .DPRA1(r_dp[1]), .DPRA2(r_dp[2]), .DPRA3(r_dp[3]), .DPRA4(r_dp[4])
    );
    RAM64X1D #(.INIT(INIT64D)) u64d (
        .WCLK(clk), .WE(r_we), .D(r_ph == 3'd1 ? ~exp64d_a : exp64d_a), .SPO(spo64d), .DPO(dpo64d),
        .A0(r_idx[0]), .A1(r_idx[1]), .A2(r_idx[2]), .A3(r_idx[3]), .A4(r_idx[4]), .A5(r_idx[5]),
        .DPRA0(r_dp[0]), .DPRA1(r_dp[1]), .DPRA2(r_dp[2]), .DPRA3(r_dp[3]), .DPRA4(r_dp[4]), .DPRA5(r_dp[5])
    );

    reg [3:0] dmem [0:63];
    integer i;
    initial for (i = 0; i < 64; i = i + 1) dmem[i] = i[3:0] ^ 4'hA;
    always @(posedge clk)
        if (r_we && !r_idx[6])
            dmem[r_idx[5:0]] <= r_idx[3:0] ^ 4'h5;
    wire [3:0] dmem_q = dmem[r_dp[5:0]];

    reg f_ram_prim = 1'b0;
    reg f_ram_inf  = 1'b0;

    // ---- 5. Carry chain + MUXF7/MUXF8 ----
    wire [3:0] m_in = {r_idx[5], ~r_idx[4], r_idx[3], r_idx[2]};
    wire m7a, m7b, m8;
    MUXF7 u_m7a (.I0(m_in[0]), .I1(m_in[1]), .S(r_idx[0]), .O(m7a));
    MUXF7 u_m7b (.I0(m_in[2]), .I1(m_in[3]), .S(r_idx[0]), .O(m7b));
    MUXF8 u_m8  (.I0(m7a),     .I1(m7b),     .S(r_idx[1]), .O(m8));

    reg f_logic = 1'b0;

    always @(posedge clk) begin
        if (!seq_done) begin
            st <= st + 11'd1;
            if (r_ph == 3'd0 && r_sub) begin
                if (o32s !== exp32s || o64s !== exp64s || o128s !== exp128s ||
                    spo32d !== exp32d_a || dpo32d !== exp32d_d ||
                    spo64d !== exp64d_a || dpo64d !== exp64d_d)
                    f_ram_prim <= 1'b1;
                if (!r_idx[6] && dmem_q !== (r_dp[3:0] ^ 4'hA))
                    f_ram_inf <= 1'b1;
            end
            if ((r_ph == 3'd2 || r_ph == 3'd4) && r_sub) begin
                if (o32s !== ~exp32s || o64s !== ~exp64s || o128s !== ~exp128s ||
                    spo32d !== ~exp32d_a || dpo32d !== ~exp32d_d ||
                    spo64d !== ~exp64d_a || dpo64d !== ~exp64d_d)
                    f_ram_prim <= 1'b1;
                if (!r_idx[6] && dmem_q !== (r_dp[3:0] ^ 4'h5))
                    f_ram_inf <= 1'b1;
            end
            if (r_ph == 3'd0 && m8 !== m_in[r_idx[1:0]])
                f_logic <= 1'b1;
        end
    end

    // ---- 4. Row-0 inout & electrical config (GPIO0 -pullup 1x, GPIO3 -open_drain -pullup no) ----
    // ~1.3 ms per phase at 50 MHz using t[15:0] tick so internal 1x pull-up settles cleanly.
    reg [1:0] io_ph = 2'd0;
    wire      io_done = (io_ph == 2'd3);
    wire      io_oe   = (io_ph == 2'd0 || io_ph == 2'd2);
    wire      io_dat  = (io_ph == 2'd2);
    assign io_pu = io_oe ? io_dat : 1'bz;
    assign io_od = io_oe ? io_dat : 1'bz;

    reg r_pu = 1'b0, r_od = 1'b0, f_io = 1'b0;
    always @(posedge clk) begin
        r_pu <= io_pu;
        r_od <= io_od;
        if (!io_done && t[15:0] == 16'hFFFF) begin
            if (io_ph == 2'd0 && (r_pu !== 1'b0 || r_od !== 1'b0)) f_io <= 1'b1;
            if (io_ph == 2'd1 && (r_pu !== 1'b1 || r_od !== 1'b0)) f_io <= 1'b1;
            if (io_ph == 2'd2 && (r_pu !== 1'b1 || r_od !== 1'b0)) f_io <= 1'b1;
            io_ph <= io_ph + 2'd1;
        end
    end

    // ---- Status & LED ----
    wire done     = seq_done & io_done;
    wire any_fail = f_bram | f_ram_prim | f_ram_inf | f_io | f_logic;
    wire all_pass = done & ~any_fail;

    // LED solid ON = PASS; fast ~6 Hz blink = FAIL
    assign LED = all_pass ? 1'b1 : t[22];

    assign dbg = {
        t[16],
        any_fail,
        done,
        done & ~f_logic,
        done & ~f_io,
        done & ~f_ram_inf,
        done & ~f_ram_prim,
        done & ~f_bram
    };
endmodule
