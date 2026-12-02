-- Breathe: the Shrike Lite's LED fades in and out, about once in 1.3 s.
-- The VHDL version of breathe.v; both use breathe.pcf.
--
-- An 8-bit PWM at 195 kHz sets the LED's brightness, and a slower count
-- sweeps that brightness up and down. clk_en holds the on-chip oscillator on
-- (see blink.vhd).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity breathe is
    port (
        clk    : in  std_logic;
        led    : out std_logic;
        clk_en : out std_logic
    );
end entity;

architecture rtl of breathe is
    signal t     : unsigned(25 downto 0) := (others => '0');
    signal pwm   : unsigned(7 downto 0)  := (others => '0');
    signal level : unsigned(7 downto 0)  := (others => '0');
begin
    clk_en <= '1';

    process (clk)
    begin
        if rising_edge(clk) then
            t   <= t + 1;
            pwm <= pwm + 1;
        end if;
    end process;

    -- Up for one half of the sweep, down for the other.
    level <= not t(24 downto 17) when t(25) = '1' else t(24 downto 17);

    led <= '1' when pwm < level else '0';
end architecture;
