-- This testbench creates a 50 MHz clock, like the FPGA's on-chip clock, and sets
-- ticks to 9, so the LED changes every 10 cycles (200 ns), instead of once a second.
-- The signals are recorded so we can inspect them with the waveform viewer.
--
-- To run this: make simulate SRC=examples/blink/fpga/blink.vhd

library ieee;
use ieee.std_logic_1164.all;

entity blink_tb is
end entity;

architecture sim of blink_tb is
    signal clk    : std_logic := '0';
    signal led    : std_logic;
    signal clk_en : std_logic;
begin
    -- 50 MHz: 20 ns per cycle
    clk <= not clk after 10 ns;

    dut : entity work.blink
        generic map (ticks => 9)
        port map (clk => clk, led => led, clk_en => clk_en);

    -- Check that the LED toggles every 10 cycles, then end the simulation.
    process
        variable expected : std_logic := '0';
    begin
        for n in 1 to 4 loop
            for i in 1 to 10 loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;
            expected := not expected;
            assert led = expected
                report "FAIL: led is " & std_logic'image(led) & " after " &
                       integer'image(10 * n) & " cycles"
                severity failure;
        end loop;
        report "PASS: led toggles every 10 cycles";
        std.env.finish;
    end process;
end architecture;
