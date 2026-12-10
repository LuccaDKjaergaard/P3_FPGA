library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.FIXED_PKG.ALL;

entity uart_results is
    Port (
        sysclk         : in  STD_LOGIC;
        result_ready   : in  STD_LOGIC;

        mean_value     : in  ufixed(11 downto -8);
        variance_value : in  ufixed(23 downto -8);
        crest2_value   : in  ufixed(12 downto -8);
        msd_value      : in  ufixed(23 downto -8);
        kurtosis_value : in  ufixed(12 downto -8);

        fault_type     : in  STD_LOGIC_VECTOR(2 downto 0);
        uart_tx        : out STD_LOGIC
    );
end uart_results;

architecture Behavioral of uart_results is

    constant CLK_HZ : integer := 12_000_000;
    constant BAUD   : integer := 115200;

    constant CLKS_PER_BIT : integer :=
        CLK_HZ / BAUD;

    -- UART state machine
    type state_type is (
        IDLE,
        LOAD_BYTE,
        SEND_BYTE
    );

    signal state : state_type := IDLE;

    -- Storage for five 32-bit results
    -- and one 4-bit fault type
    signal data_buffer : STD_LOGIC_VECTOR(163 downto 0)
        := (others => '0');

    -- UART frame: start bit, 8 data bits, stop bit
    signal tx_frame : STD_LOGIC_VECTOR(9 downto 0)
        := (others => '1');

    signal baud_counter : integer range
        0 to CLKS_PER_BIT - 1 := 0;

    signal bit_counter : integer range 0 to 9 := 0;

    -- 40 hexadecimal characters
    -- 1 fault type character
    -- 5 commas and CR/LF
    signal char_index : integer range 0 to 47 := 0;

    signal ready_previous : STD_LOGIC := '0';

    -- Convert a 4-bit hexadecimal value to ASCII
    function hex_to_ascii(
        nibble : STD_LOGIC_VECTOR(3 downto 0)
    ) return STD_LOGIC_VECTOR is

        variable n : integer range 0 to 15;

    begin

        n := to_integer(unsigned(nibble));

        if n < 10 then

            return std_logic_vector(
                to_unsigned(48 + n, 8)
            );

        else

            return std_logic_vector(
                to_unsigned(55 + n, 8)
            );

        end if;

    end function;

begin

    -- UART output is high when idle
    uart_tx <= tx_frame(0)
        when state = SEND_BYTE else '1';

    process(sysclk)

        variable byte_value : STD_LOGIC_VECTOR(7 downto 0);

    begin

        if rising_edge(sysclk) then

            ready_previous <= result_ready;

            case state is

                ----------------------------------------
                -- Wait for completed calculations
                ----------------------------------------
                when IDLE =>

                    if result_ready = '1' and
                       ready_previous = '0' then

                        -- Store all five results
                        -- and the identified fault type
                        data_buffer <=

                            std_logic_vector(
                                resize(
                                    unsigned(to_slv(mean_value)),
                                    32
                                )
                            ) &

                            std_logic_vector(
                                resize(
                                    unsigned(to_slv(variance_value)),
                                    32
                                )
                            ) &

                            std_logic_vector(
                                resize(
                                    unsigned(to_slv(crest2_value)),
                                    32
                                )
                            ) &

                            std_logic_vector(
                                resize(
                                    unsigned(to_slv(msd_value)),
                                    32
                                )
                            ) &

                            std_logic_vector(
                                resize(
                                    unsigned(to_slv(kurtosis_value)),
                                    32
                                )
                            ) &

                            ('0' & fault_type);

                        char_index <= 0;

                        state <= LOAD_BYTE;

                    end if;

                ----------------------------------------
                -- Prepare next ASCII character
                ----------------------------------------
                when LOAD_BYTE =>

                    case char_index is

                        -- Comma between results
                        when 8 | 17 | 26 | 35 | 44 =>

                            byte_value := x"2C";

                        -- Carriage return
                        when 46 =>

                            byte_value := x"0D";

                        -- Line feed
                        when 47 =>

                            byte_value := x"0A";

                        -- Hexadecimal character
                        -- including fault type
                        when others =>

                            byte_value := hex_to_ascii(
                                data_buffer(163 downto 160)
                            );

                            data_buffer <=
                                data_buffer(159 downto 0)
                                & "0000";

                    end case;

                    -- Stop bit, data bits, start bit
                    tx_frame <= '1' & byte_value & '0';

                    baud_counter <= 0;
                    bit_counter  <= 0;

                    state <= SEND_BYTE;

                ----------------------------------------
                -- Transmit UART frame
                ----------------------------------------
                when SEND_BYTE =>

                    if baud_counter = CLKS_PER_BIT - 1 then

                        baud_counter <= 0;

                        if bit_counter = 9 then

                            if char_index = 47 then

                                state <= IDLE;

                            else

                                char_index <= char_index + 1;

                                state <= LOAD_BYTE;

                            end if;

                        else

                            tx_frame <=
                                '1' & tx_frame(9 downto 1);

                            bit_counter <= bit_counter + 1;

                        end if;

                    else

                        baud_counter <= baud_counter + 1;

                    end if;

            end case;

        end if;

    end process;

end Behavioral;