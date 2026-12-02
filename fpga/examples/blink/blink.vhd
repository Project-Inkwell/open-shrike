-- Toggles the LED once a second, using the 50 MHz on-chip oscillator
-- VHDL version of blink.v, both use blink.pcf
--
-- clk_en enables the oscillator, so it is held at 1.
-- The LED toggles every ticks + 1 cycles. The testbench (blink_tb.vhd) sets ticks to 9,
-- so the simulation doesn't need 50 million cycles.
--
-- GHDL lowercases all names, so use lowercase port names (as in blink.pcf).
library ieee;
use ieee.std_logic_1164.all;

entity blink is
    generic (
        ticks : positive := 50_000_000
    );
    port (
        clk    : in  std_logic;
        led    : out std_logic;
        clk_en : out std_logic
    );
end entity;

architecture rtl of blink is
    signal counter    : integer range 0 to ticks := 0;
    signal led_status : std_logic := '0';
begin
    clk_en <= '1';

    process (clk)
    begin
        if rising_edge(clk) then
            if counter = ticks then
                led_status <= not led_status;
                counter    <= 0;
            else
                counter <= counter + 1;
            end if;
        end if;
    end process;

    led <= led_status;
end architecture;
