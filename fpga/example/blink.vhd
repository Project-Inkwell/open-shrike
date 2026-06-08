-- Same blink design as blink.v, in VHDL, to show the GHDL path.
--   build with:  make SRC=example/blink.vhd TOP=blink
--
-- Note the output-ENABLE ports (LED_en, clk_en) tied to '1': without them the
-- SLG47910 output buffer stays off and the pad floats dim. See blink.v.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity blink is
    port (
        clk    : in  std_logic;
        LED    : out std_logic;     -- pad (31, 6)
        LED_en : out std_logic;     -- output-enable for the LED pad (31, 6)
        clk_en : out std_logic      -- clock-enable, pad (0, 25)
    );
end entity;

architecture rtl of blink is
    signal counter    : unsigned(31 downto 0) := (others => '0');
    signal led_status : std_logic := '0';
begin
    LED_en <= '1';
    clk_en <= '1';

    process (clk)
    begin
        if rising_edge(clk) then
            counter <= counter + 1;
            if counter = to_unsigned(50000000, 32) then
                led_status <= not led_status;
                counter    <= (others => '0');
            end if;
        end if;
    end process;

    LED <= led_status;
end architecture;
