library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity adc is
    Port (
        sysclk      : in  STD_LOGIC;
        xadc_p      : in  STD_LOGIC;
        xadc_n      : in  STD_LOGIC;
        adc_value   : out STD_LOGIC_VECTOR(11 downto 0) := (others => '0');
        value_ready : out STD_LOGIC := '0'
    );
end adc;

architecture Behavioral of adc is

    -- XADC initialisation:
    component xadc_wiz_0
        Port (
            daddr_in : in  STD_LOGIC_VECTOR(6 downto 0);
            dclk_in  : in  STD_LOGIC;
            den_in   : in  STD_LOGIC;
            di_in    : in  STD_LOGIC_VECTOR(15 downto 0);
            dwe_in   : in  STD_LOGIC;
            reset_in : in  STD_LOGIC;
            vauxp4   : in  STD_LOGIC;
            vauxn4   : in  STD_LOGIC;
            vp_in    : in  STD_LOGIC;
            vn_in    : in  STD_LOGIC;
            do_out   : out STD_LOGIC_VECTOR(15 downto 0);
            drdy_out : out STD_LOGIC;
            eoc_out  : out STD_LOGIC
        );
    end component;

    -- XADC signals:
    signal eoc, data_ready : STD_LOGIC;
    signal xadc_data : STD_LOGIC_VECTOR(15 downto 0);

begin

    -- Connect to XADC:
    XADC_inst : xadc_wiz_0
        port map (
            dclk_in  => sysclk,
            daddr_in => "0010100",
            den_in   => eoc,
            di_in    => (others => '0'),
            dwe_in   => '0',
            reset_in => '0',
            vauxp4   => xadc_p, -- analog pin 15
            vauxn4   => xadc_n, -- analog pin 15
            vp_in    => '0',
            vn_in    => '0',
            do_out   => xadc_data,
            drdy_out => data_ready,
            eoc_out  => eoc -- end of conversion
        );

    process(sysclk)
    begin
        if rising_edge(sysclk) then
            value_ready <= data_ready; -- update global flag

            if data_ready = '1' then
                adc_value <= xadc_data(15 downto 4); -- copy XADC readout to global signal
            end if;
        end if;
    end process;

end Behavioral;