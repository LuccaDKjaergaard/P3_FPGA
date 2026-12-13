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
    constant N_FIXED : ufixed(15 downto 0) := to_ufixed(NUM_SAMPLES, 15, 0);

    -- Timing configuration:
    constant CLK_HZ : integer := 12_000_000;
    constant MEASUREMENT_INTERVAL : integer := 60; -- 1 minute
    constant WAIT_CYCLES : integer := CLK_HZ * MEASUREMENT_INTERVAL;
    constant CALC_CYCLES : integer := 10;

    -- Timing counters:
    signal wait_count : integer range 0 to WAIT_CYCLES - 1 := 0;
    signal calc_count : integer range 0 to CALC_CYCLES - 1 := 0;

    -- Initialise array:
    type adc_array is array (0 to NUM_SAMPLES - 1) of ufixed(11 downto 0);
    signal adc_buffer : adc_array;

    -- Use dedicated block RAM instead of distributed RAM:
    attribute ram_style : string;
    attribute ram_style of adc_buffer : signal is "block";

    signal i : integer range 0 to NUM_SAMPLES - 1 := 0; -- standard counter

    -- Mean:
    signal adc_sum    : unsigned(27 downto 0) := (others => '0');
    signal mean_value : ufixed(11 downto -8) := (others => '0');

    -- DC removal:
    signal adc_sample : ufixed(11 downto 0);
    signal adc_ac     : sfixed(12 downto -8);

    -- Variance:
    signal adc_squared_signed : sfixed(25 downto -16);
    signal adc_squared        : ufixed(23 downto -16);
    signal sum_squared        : ufixed(39 downto -16) := (others => '0');
    signal variance_value     : ufixed(23 downto -16) := (others => '0');

    -- Crest Factor squared:
    signal max_squared : ufixed(23 downto -16) := (others => '0');
    signal crest_value : ufixed(12 downto -8) := (others => '0');

    -- MSD:
    signal previous_sample : unsigned(11 downto 0) := (others => '0');
    signal sample_diff  : signed(12 downto 0);
    signal diff_squared : signed(25 downto 0);
    signal msd_sum : unsigned(39 downto 0) := (others => '0');
    signal msd_value : ufixed(23 downto -8) := (others => '0');

    -- Kurtosis:
    signal adc_fourth : ufixed(47 downto -16);
    signal sum_fourth : ufixed(63 downto -16) := (others => '0');
    signal moment4 : ufixed(47 downto -16) := (others => '0');
    signal variance_squared : ufixed(47 downto -16) := (others => '0');
    signal kurtosis_value : ufixed(12 downto -8) := (others => '0');

    -- Preserve variance_squared register so Vivado doesn't remove it if it's unused:
    attribute DONT_TOUCH : string;
    attribute DONT_TOUCH of variance_squared : signal is "yes";

    -- State machine:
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

    -- Outputs (updated by FSM):
    
    Mean <= mean_value;
    Variance <= resize(variance_value, 23, -8);
    Crest2 <= crest_value;
    MSD <= msd_value;
    Kurtosis <= kurtosis_value;

    result_ready <= '1' when state = DONE else '0'; -- high for 1 clk-cycle

    -- Isolate AC (by removing DC):
    adc_ac <= resize(to_sfixed(adc_sample) - to_sfixed(mean_value), 12, -8);

    -- Square DC-corrected sample:
    adc_squared_signed <= adc_ac * adc_ac;
    adc_squared <= ufixed(adc_squared_signed(23 downto -16));

    sample_diff <= signed('0' & adc_value) - signed('0' & previous_sample); -- MSD difference
    diff_squared <= sample_diff * sample_diff; -- square difference
    adc_fourth <= resize(adc_squared * adc_squared, 47, -16); -- fourth power

    process(sysclk)
    begin
        if rising_edge(sysclk) then

            if wait_count < WAIT_CYCLES - 1 then -- how many clock cycles have passed?
               wait_count <= wait_count + 1;
            end if;

            case state is

                -- Store and sum 40000 samples:
                when COLLECT =>
                    if value_ready = '1' then
                        adc_buffer(i) <= to_ufixed(adc_value, 11, 0); -- read adc value to buffer
                        adc_sum <= adc_sum + resize(unsigned(adc_value), 28); -- accumulate adc sum

                        if i > 0 then
                            msd_sum <= msd_sum + resize(unsigned(diff_squared), 40); -- accumulate MSD sum
                        end if;

                        previous_sample <= unsigned(adc_value); -- used for MSD

                        if i = NUM_SAMPLES - 1 then -- if all samples have been read
                            i <= 0;
                            state <= CALC_MEAN; -- next state
                        else -- repeat
                            i <= i + 1; 
                        end if;
                    end if;

                -- Calculate mean (10 clock cycles):
                when CALC_MEAN =>
                    if calc_count = CALC_CYCLES - 1 then
                        mean_value <= resize(to_ufixed(adc_sum, 27, 0) / N_FIXED, 11, -8);

                        calc_count <= 0; -- reset counter
                        state <= READ_SAMPLE; -- next state
                    else
                        calc_count <= calc_count + 1; -- keep counting up to 10
                    end if;

                when READ_SAMPLE =>
                    adc_sample <= adc_buffer(i); -- read next sample from array
                    state <= ACCUMULATE; -- next state

                -- Accumulate statistical parameters:
                when ACCUMULATE =>

                    -- Sum squared samples (Variance)
                    sum_squared <= resize(sum_squared + adc_squared, 39, -16);

                    -- Find maximum squared sample for Crest2
                    if adc_squared > max_squared then -- if current adc_squared is bigger
                        max_squared <= adc_squared; -- update max value
                    end if;

                    sum_fourth <= resize(sum_fourth + adc_fourth, 63, -16); -- sum fourth power for kurtosis

                    if i = NUM_SAMPLES - 1 then -- are all samples processed?
                        state <= CALC_VARIANCE; -- next state
                    else
                        i <= i + 1;
                        state <= READ_SAMPLE; -- repeat
                    end if;

                -- Calculate Variance (10 clock cycles):
                when CALC_VARIANCE =>
                    if calc_count = CALC_CYCLES - 1 then
                        variance_value <= resize(sum_squared / N_FIXED, 23, -16);
                        calc_count <= 0;
                        state <= CALC_CREST; -- next state
                    else
                        calc_count <= calc_count + 1;
                    end if;

                -- Calculate crest factor squared (10 clock cycles):
                when CALC_CREST =>
                    if calc_count = CALC_CYCLES - 1 then
                        if variance_value /= 0 then -- check if /=0 so we don't divide by 0
                            crest_value <= resize(max_squared / variance_value, 12, -8);
                        else
                            crest_value <= (others => '0');
                        end if;

                        calc_count <= 0;
                        state <= CALC_MSD; -- next state
                    else
                        calc_count <= calc_count + 1;
                    end if;

                -- Calculate MSD (10 clock cycles):
                when CALC_MSD =>
                    if calc_count = CALC_CYCLES - 1 then
                        msd_value <= resize(to_ufixed(msd_sum, 39, 0) / to_ufixed(NUM_SAMPLES - 1, 15, 0), 23, -8);

                        calc_count <= 0;
                        state <= CALC_MOMENT4; -- next state
                    else
                        calc_count <= calc_count + 1;
                    end if;

                -- Calculate fourth central moment and squared variance:
                when CALC_MOMENT4 =>
                    if calc_count = CALC_CYCLES - 1 then
                        moment4 <= resize(sum_fourth / N_FIXED, 47, -16);
                        variance_squared <= resize(variance_value * variance_value, 47, -16);

                        calc_count <= 0;
                        state <= CALC_KURTOSIS; -- next state
                    else
                        calc_count <= calc_count + 1;
                    end if;

                -- Calculate kurtosis (10 clock cycles)
                when CALC_KURTOSIS =>
                    if calc_count = CALC_CYCLES - 1 then
                        if variance_squared /= 0 then -- so we don't divide by 0
                            kurtosis_value <= resize(moment4 / variance_squared, 12, -8);
                        else
                            kurtosis_value <= (others => '0');
                        end if;

                        calc_count <= 0;
                        state <= DONE; -- next state
                    else
                        calc_count <= calc_count + 1;
                    end if;

                -- Reset accumulators
                when DONE =>
                    i <= 0;

                    -- Reset variables used for calculations:
                    adc_sum <= (others => '0');
                    sum_squared <= (others => '0');
                    max_squared <= (others => '0');
                    msd_sum <= (others => '0');
                    sum_fourth <= (others => '0');
                    previous_sample <= (others => '0');

                    calc_count <= 0;
                    state <= WAIT_NEXT; -- next state

                -- Wait until next measurement interval:
                when WAIT_NEXT =>
                    if wait_count = WAIT_CYCLES - 1 then
                        wait_count <= 0;
                        state <= COLLECT; -- first state
                    end if;
            end case;
            
        end if;
    end process;

end Behavioral;