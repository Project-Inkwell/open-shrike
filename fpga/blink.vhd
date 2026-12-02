-- Blink: the Shrike Lite's LED toggles once a second, from the 50 MHz on-chip
-- oscillator. The VHDL version of blink.v; both use blink.pcf.
--
-- clk_en drives the oscillator's enable (pad 0 25): held at 1, or the
-- oscillator does not run. An output pad's own enable needs no port: the
-- flow holds it.
--
-- GHDL lowercases VHDL names, so name the ports in lowercase (as the pin
-- file does): a port LED would reach the pin file as led.
library ieee;
use ieee.std_logic_1164.all;

entity blink is
    port (
        clk    : in  std_logic;
        led    : out std_logic;
        clk_en : out std_logic
    );
end entity;

architecture rtl of blink is
    signal counter    : integer range 0 to 50_000_000 := 0;
    signal led_status : std_logic := '0';
begin
    clk_en <= '1';

    process (clk)
    begin
        if rising_edge(clk) then
            if counter = 50_000_000 then
                led_status <= not led_status;
                counter    <= 0;
            else
                counter <= counter + 1;
            end if;
        end if;
    end process;

    led <= led_status;
end architecture;
