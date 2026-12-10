library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.FIXED_PKG.ALL;

entity calculations is
    Port (
        sysclk       : in STD_LOGIC;
        value_ready  : in STD_LOGIC;
        adc_value    : in STD_LOGIC_VECTOR(11 downto 0);

        Mean         : out ufixed(11 downto -8);
        Variance     : out ufixed(23 downto -8);
        Crest2       : out ufixed(12 downto -8);
        MSD          : out ufixed(23 downto -8);
        Kurtosis     : out ufixed(12 downto -8);
        result_ready : out STD_LOGIC
    );
end calculations;

architecture Behavioral of calculations is

    constant NUM_SAMPLES : integer := 40000;

    constant N_FIXED : ufixed(15 downto 0) :=
        to_ufixed(NUM_SAMPLES, 15, 0);


    -- Timing configuration
    constant CLK_HZ : integer := 12_000_000;

    constant MEASUREMENT_INTERVAL : integer := 10;

    constant WAIT_CYCLES : integer :=
        CLK_HZ * MEASUREMENT_INTERVAL;

    constant CALC_CYCLES : integer := 10;


    -- Timing counters
    signal calc_count : integer range 0 to CALC_CYCLES - 1
        := 0;

    signal minute_count : integer range 0 to WAIT_CYCLES - 1
        := 0;


    -- Array
    type adc_array is array (0 to NUM_SAMPLES - 1)
        of unsigned(11 downto 0);

    signal adc_buffer : adc_array;

    -- Prefer dedicated Block RAM
    attribute ram_style : string;
    attribute ram_style of adc_buffer : signal is "block";

    signal i : integer range 0 to NUM_SAMPLES - 1 := 0;


    -- Mean
    signal adc_sum : unsigned(27 downto 0)
        := (others => '0');

    signal mean_value : ufixed(11 downto -8)
        := (others => '0');


    -- DC removal
    signal adc_sample : unsigned(11 downto 0);
    signal adc_ac     : sfixed(12 downto -8);


    -- Variance
    signal adc_squared_signed : sfixed(25 downto -16);
    signal adc_squared        : ufixed(23 downto -16);

    signal sum_squared : ufixed(39 downto -16)
        := (others => '0');

    signal variance_value : ufixed(23 downto -16)
        := (others => '0');


    -- Crest Factor squared
    signal max_squared : ufixed(23 downto -16)
        := (others => '0');

    signal crest_value : ufixed(12 downto -8)
        := (others => '0');


    -- MSD
    signal previous_sample : unsigned(11 downto 0)
        := (others => '0');

    signal sample_diff  : signed(12 downto 0);
    signal diff_squared : signed(25 downto 0);

    signal msd_sum : unsigned(39 downto 0)
        := (others => '0');

    signal msd_value : ufixed(23 downto -8)
        := (others => '0');


    -- Kurtosis
    signal adc_fourth : ufixed(47 downto -16);

    signal sum_fourth : ufixed(63 downto -16)
        := (others => '0');

    signal moment4 : ufixed(47 downto -16)
        := (others => '0');

    -- Separate register for squared variance
    signal variance_squared : ufixed(47 downto -16)
        := (others => '0');

    signal kurtosis_value : ufixed(12 downto -8)
        := (others => '0');


    -- Preserve variance_squared register
    attribute DONT_TOUCH : string;
    attribute DONT_TOUCH of variance_squared : signal
        is "yes";


    -- State machine
    type state_type is (
        COLLECT,
        CALC_MEAN,
        READ_SAMPLE,
        ACCUMULATE,
        CALC_VARIANCE,
        CALC_CREST,
        CALC_MSD,
        CALC_MOMENT4,
        CALC_KURTOSIS,
        DONE,
        WAIT_NEXT
    );

    signal state : state_type := COLLECT;

begin

    -- Outputs
    Mean <= mean_value;
    Variance <= resize(variance_value, 23, -8);
    Crest2 <= crest_value;
    MSD <= msd_value;
    Kurtosis <= kurtosis_value;

    result_ready <= '1' when state = DONE else '0';


    -- Remove DC
    adc_ac <= resize(
        to_sfixed(to_ufixed(adc_sample, 11, 0))
        - to_sfixed(mean_value),
        12, -8);


    -- Square DC-corrected sample
    adc_squared_signed <= adc_ac * adc_ac;

    adc_squared <= ufixed(
        adc_squared_signed(23 downto -16));


    -- MSD difference
    sample_diff <= signed('0' & adc_value)
                 - signed('0' & previous_sample);


    -- Square difference
    diff_squared <= sample_diff * sample_diff;


    -- Fourth power
    adc_fourth <= resize(
        adc_squared * adc_squared,
        47, -16);


    process(sysclk)
    begin
        if rising_edge(sysclk) then

            -- Count clock cycles since measurement start
            if minute_count < WAIT_CYCLES - 1 then
                minute_count <= minute_count + 1;
            end if;


            case state is

                ----------------------------------------
                -- Store and sum 40000 samples
                ----------------------------------------
                when COLLECT =>

                    if value_ready = '1' then

                        adc_buffer(i) <= unsigned(adc_value);

                        adc_sum <= adc_sum
                            + resize(unsigned(adc_value), 28);


                        -- MSD accumulation
                        if i > 0 then

                            msd_sum <= msd_sum
                                + resize(
                                    unsigned(diff_squared), 40);

                        end if;

                        previous_sample <= unsigned(adc_value);


                        if i = NUM_SAMPLES - 1 then
                            i <= 0;
                            state <= CALC_MEAN;
                        else
                            i <= i + 1;
                        end if;

                    end if;


                ----------------------------------------
                -- Calculate Mean (10 clock cycles)
                ----------------------------------------
                when CALC_MEAN =>

                    if calc_count = CALC_CYCLES - 1 then

                        mean_value <= resize(
                            to_ufixed(adc_sum, 27, 0)
                            / N_FIXED,
                            11, -8);

                        calc_count <= 0;
                        state <= READ_SAMPLE;

                    else
                        calc_count <= calc_count + 1;
                    end if;


                ----------------------------------------
                -- Read sample from array
                ----------------------------------------
                when READ_SAMPLE =>

                    adc_sample <= adc_buffer(i);

                    state <= ACCUMULATE;


                ----------------------------------------
                -- Accumulate statistical parameters
                ----------------------------------------
                when ACCUMULATE =>

                    -- Sum squared samples (Variance)
                    sum_squared <= resize(
                        sum_squared + adc_squared,
                        39, -16);


                    -- Find maximum squared sample (Crest2)
                    if adc_squared > max_squared then
                        max_squared <= adc_squared;
                    end if;


                    -- Sum fourth power (Kurtosis)
                    sum_fourth <= resize(
                        sum_fourth + adc_fourth,
                        63, -16);


                    -- Check if all samples are processed
                    if i = NUM_SAMPLES - 1 then
                        state <= CALC_VARIANCE;
                    else
                        i <= i + 1;
                        state <= READ_SAMPLE; 
                    end if;


                ----------------------------------------
                -- Calculate Variance (10 clock cycles)
                ----------------------------------------
                when CALC_VARIANCE =>

                    if calc_count = CALC_CYCLES - 1 then

                        variance_value <= resize(
                            sum_squared / N_FIXED,
                            23, -16);

                        calc_count <= 0;
                        state <= CALC_CREST;

                    else
                        calc_count <= calc_count + 1;
                    end if;


                ----------------------------------------
                -- Calculate Crest Factor squared
                -- (10 clock cycles)
                ----------------------------------------
                when CALC_CREST =>

                    if calc_count = CALC_CYCLES - 1 then

                        if variance_value /= 0 then

                            crest_value <= resize(
                                max_squared / variance_value,
                                12, -8);

                        else

                            crest_value <= (others => '0');

                        end if;

                        calc_count <= 0;
                        state <= CALC_MSD;

                    else
                        calc_count <= calc_count + 1;
                    end if;


                ----------------------------------------
                -- Calculate MSD (10 clock cycles)
                ----------------------------------------
                when CALC_MSD =>

                    if calc_count = CALC_CYCLES - 1 then

                        msd_value <= resize(
                            to_ufixed(msd_sum, 39, 0)
                            / to_ufixed(NUM_SAMPLES - 1, 15, 0),
                            23, -8);

                        calc_count <= 0;
                        state <= CALC_MOMENT4;

                    else
                        calc_count <= calc_count + 1;
                    end if;


                ----------------------------------------
                -- Calculate fourth central moment
                -- and register squared variance
                ----------------------------------------
                when CALC_MOMENT4 =>

                    if calc_count = CALC_CYCLES - 1 then

                        moment4 <= resize(
                            sum_fourth / N_FIXED,
                            47, -16);


                        -- Register squared variance
                        variance_squared <= resize(
                            variance_value * variance_value,
                            47, -16);


                        calc_count <= 0;
                        state <= CALC_KURTOSIS;

                    else
                        calc_count <= calc_count + 1;
                    end if;


                ----------------------------------------
                -- Calculate Kurtosis (10 clock cycles)
                ----------------------------------------
                when CALC_KURTOSIS =>

                    if calc_count = CALC_CYCLES - 1 then

                        if variance_squared /= 0 then

                            kurtosis_value <= resize(
                                moment4 / variance_squared,
                                12, -8);

                        else

                            kurtosis_value <= (others => '0');

                        end if;

                        calc_count <= 0;
                        state <= DONE;

                    else
                        calc_count <= calc_count + 1;
                    end if;


                ----------------------------------------
                -- Reset accumulators
                ----------------------------------------
                when DONE =>

                    i <= 0;

                    adc_sum <= (others => '0');
                    sum_squared <= (others => '0');
                    max_squared <= (others => '0');
                    msd_sum <= (others => '0');
                    sum_fourth <= (others => '0');
                    previous_sample <= (others => '0');

                    calc_count <= 0;

                    state <= WAIT_NEXT;


                ----------------------------------------
                -- Wait until next measurement interval
                ----------------------------------------
                when WAIT_NEXT =>

                    if minute_count = WAIT_CYCLES - 1 then

                        minute_count <= 0;

                        state <= COLLECT;

                    end if;


            end case;

        end if;
    end process;

end Behavioral;