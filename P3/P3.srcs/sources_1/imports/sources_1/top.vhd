library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.FIXED_PKG.ALL;
use work.threshold.ALL;

entity xadc_top is
    Port (
        sysclk      : in    STD_LOGIC;
        xadc_p      : in    STD_LOGIC;
        xadc_n      : in    STD_LOGIC;
        motor_fault : out   STD_LOGIC := '0';
        scl         : inout STD_LOGIC;
        sda         : inout STD_LOGIC;
        uart_tx     : out   STD_LOGIC
    );
end xadc_top;

architecture Behavioral of xadc_top is

    -- Outputs from adc.vhd
    signal adc_value   : STD_LOGIC_VECTOR(11 downto 0);
    signal value_ready : STD_LOGIC;

    -- Outputs from beregninger.vhd
    -- All values have 8 fractional bits
    signal mean_value     : ufixed(11 downto -8);
    signal variance_value : ufixed(23 downto -8);
    signal crest2_value   : ufixed(12 downto -8);
    signal msd_value      : ufixed(23 downto -8);
    signal kurtosis_value : ufixed(12 downto -8);
    signal result_ready   : STD_LOGIC;

    -- Individual fault flags
    -- Bit 0 = Mean
    -- Bit 1 = Crest2
    -- Bit 2 = MSD
    -- Bit 3 = Kurtosis
    signal fault_flags : STD_LOGIC_VECTOR(3 downto 0)
        := (others => '0');

    -- Display signals
    signal pin_ok     : STD_LOGIC := '0';
    signal pin_motor  : STD_LOGIC := '0';
    signal pin_sensor : STD_LOGIC := '0';

    -- Status signals
    signal measurement_valid : STD_LOGIC := '0';
    signal motor_fault_int   : STD_LOGIC := '0';
    signal sensor_fault      : STD_LOGIC := '0';

    -- Identified fault type
    signal fault_type : STD_LOGIC_VECTOR(2 downto 0);

    -- Delayed result_ready for UART
    signal uart_result_ready : STD_LOGIC := '0';

begin

    ----------------------------------------
    -- ADC module
    ----------------------------------------
    ADC_inst : entity work.adc
        port map (
            sysclk      => sysclk,
            xadc_p      => xadc_p,
            xadc_n      => xadc_n,
            adc_value   => adc_value,
            value_ready => value_ready
        );

    ----------------------------------------
    -- Calculation module
    ----------------------------------------
    Beregninger_inst : entity work.beregninger
        port map (
            sysclk       => sysclk,
            value_ready  => value_ready,
            adc_value    => adc_value,
            Mean         => mean_value,
            Variance     => variance_value,
            Crest2       => crest2_value,
            MSD          => msd_value,
            Kurtosis     => kurtosis_value,
            result_ready => result_ready
        );

    ----------------------------------------
    -- Delay UART result_ready
    -- Allows fault identification to update
    -- before UART stores the results
    ----------------------------------------
    process(sysclk)
    begin

        if rising_edge(sysclk) then

            uart_result_ready <= result_ready;

        end if;

    end process;

    ----------------------------------------
    -- UART module
    ----------------------------------------
    UART_inst : entity work.uart_results
        port map (
            sysclk         => sysclk,
            result_ready   => uart_result_ready,
            mean_value     => mean_value,
            variance_value => variance_value,
            crest2_value   => crest2_value,
            msd_value      => msd_value,
            kurtosis_value => kurtosis_value,
            fault_type     => fault_type,
            uart_tx        => uart_tx
        );

    ----------------------------------------
    -- OLED display module
    ----------------------------------------
    OLED_inst : entity work.oled_top
        generic map (
            CLK_HZ     => 12_000_000,
            I2C_ADDR   => "0111100",
            COL_OFFSET => 0
        )
        port map (
            clk        => sysclk,
            pin_ok     => pin_ok,
            pin_motor  => pin_motor,
            pin_sensor => pin_sensor,
            fault_type => fault_type,
            scl        => scl,
            sda        => sda
        );
    ----------------------------------------
    -- Threshold comparisons
    ----------------------------------------
    process(sysclk)

        variable faults : STD_LOGIC_VECTOR(3 downto 0);

    begin

        if rising_edge(sysclk) then

            if result_ready = '1' then

                faults := (others => '0');

                -- Check for valid measurement
                -- Variance below 50 indicates
                -- missing signal or background noise
                if unsigned(to_slv(variance_value)) < T_VARIANCE_LOW then

                    measurement_valid <= '0';

                else

                    measurement_valid <= '1';

                    -- Mean
                    if unsigned(to_slv(mean_value)) > T_MEAN then
                        faults(0) := '1';
                    end if;

                    -- Crest Factor squared
                    if unsigned(to_slv(crest2_value)) > T_CREST2 then
                        faults(1) := '1';
                    end if;

                    -- MSD
                    if unsigned(to_slv(msd_value)) > T_MSD then
                        faults(2) := '1';
                    end if;

                    -- Kurtosis
                    if unsigned(to_slv(kurtosis_value)) > T_KURTOSIS then
                        faults(3) := '1';
                    end if;

                end if;

                fault_flags <= faults;

            end if;

        end if;

    end process;

    ----------------------------------------
    -- Fault identification module
    ----------------------------------------
    Fejlidentifikation_inst : entity work.fejlidentifikation
        port map (
            fault_flags       => fault_flags,
            measurement_valid => measurement_valid,
            fault_type        => fault_type
        );

    ----------------------------------------
    -- Motor fault detection
    -- A single exceeded threshold is enough
    -- Requires a valid measurement
    ----------------------------------------
    motor_fault_int <= '1'
        when fault_flags /= "0000" and
             measurement_valid = '1'
        else '0';

    ----------------------------------------
    -- Sensor / measurement fault detection
    ----------------------------------------
    sensor_fault <= not measurement_valid;

    ----------------------------------------
    -- Physical LED output
    ----------------------------------------
    motor_fault <= motor_fault_int;

    ----------------------------------------
    -- OLED display status
    ----------------------------------------
    pin_ok <= measurement_valid and
              not motor_fault_int and
              not sensor_fault;

    pin_motor <= measurement_valid and
                 motor_fault_int and
                 not sensor_fault;

    pin_sensor <= sensor_fault;

end Behavioral;