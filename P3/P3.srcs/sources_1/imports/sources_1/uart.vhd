library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.FIXED_PKG.ALL;

entity uart is
    Port (
        sysclk         : in  STD_LOGIC;
        result_ready   : in  STD_LOGIC; -- delayed 1 CLK-cycle to wait for fault_type
        mean_value     : in  ufixed(11 downto -8); -- from calculations.vhd
        variance_value : in  ufixed(23 downto -8); -- from calculations.vhd
        crest2_value   : in  ufixed(12 downto -8); -- from calculations.vhd
        msd_value      : in  ufixed(23 downto -8); -- from calculations.vhd
        kurtosis_value : in  ufixed(12 downto -8); -- from calculations.vhd
        fault_type     : in  STD_LOGIC_VECTOR(2 downto 0); -- from errorIdentification.vhd
        uart_tx        : out STD_LOGIC
    );
end uart;

architecture Behavioral of uart is

    constant CLK_HZ : integer := 12_000_000;
    constant BAUD   : integer := 115200;
    constant CLKS_PER_BIT : integer := CLK_HZ / BAUD;

    -- UART state machine:
    type state_type is (
        IDLE,
        LOAD_BYTE,
        SEND_BYTE
    );
    signal state : state_type := IDLE; -- set state
     
    signal data_buffer : STD_LOGIC_VECTOR(163 downto 0) := (others => '0'); -- storage for five 32-bit results and one 4-bit fault type
    signal tx_buffer : STD_LOGIC_VECTOR(9 downto 0) := (others => '1'); -- UART frame: start bit, 8 data bits, stop bit = 10 bits
    signal baud_counter : integer range 0 to CLKS_PER_BIT - 1 := 0;
    signal bit_index : integer range 0 to 9 := 0;

    -- 40 hex characters, 1 fault type character, 5 commas and CR/LF = 48
    signal char_index : integer range 0 to 47 := 0;

    signal ready_previous : STD_LOGIC := '0';

    -- Convert a 4-bit hex value to ASCII:
    function hex_to_ascii(
        nibble : STD_LOGIC_VECTOR(3 downto 0)
    ) return STD_LOGIC_VECTOR is variable n : integer range 0 to 15;

    begin
        n := to_integer(unsigned(nibble));
        
        if n < 10 then
            return STD_LOGIC_VECTOR(to_unsigned(48 + n, 8)); -- "0" is 48 in ASCII
        else
            return STD_LOGIC_VECTOR(to_unsigned(55 + n, 8));
        end if;
    end function;

begin
    
    -- tx_buffer is updated synchronous to sysclk
    -- (UART output is high when idle)
    uart_tx <= tx_buffer(0) when state = SEND_BYTE else '1';

    process(sysclk)
        variable byte_to_send : STD_LOGIC_VECTOR(7 downto 0);
    begin

        if rising_edge(sysclk) then
            ready_previous <= result_ready; -- update previous ready-state
            
            case state is

                -- Wait for completed calculations:
                when IDLE =>
                    if result_ready = '1' and ready_previous = '0' then -- only triggers when going from idle to ready
                        data_buffer <= -- load calculated results and fault type
                            -- slv = standard_logic_vector
                            std_logic_vector(resize(unsigned(to_slv(mean_value)), 32)) &
                            std_logic_vector(resize(unsigned(to_slv(variance_value)), 32)) &
                            std_logic_vector(resize(unsigned(to_slv(crest2_value)), 32)) &
                            std_logic_vector(resize(unsigned(to_slv(msd_value)),32)) &
                            std_logic_vector(resize(unsigned(to_slv(kurtosis_value)), 32)) &
                            ('0' & fault_type);

                        state <= LOAD_BYTE; -- next state
                    end if;

                -- Prepare next ASCII character
                when LOAD_BYTE =>
                    case char_index is
                        when 8 | 17 | 26 | 35 | 44 =>
                            byte_to_send := x"2C"; -- comma between results
                        when 46 =>
                            byte_to_send := x"0D"; -- carriage return
                        when 47 =>
                            byte_to_send := x"0A"; -- line feed
                        when others =>
                            byte_to_send := hex_to_ascii(data_buffer(163 downto 160)); -- push next 4 bits
                            data_buffer <= data_buffer(159 downto 0) & "0000";
                    end case;

                    tx_buffer <= '1' & byte_to_send & '0'; -- stop bit, data bits, start bit

                    baud_counter <= 0;
                    state <= SEND_BYTE; -- next state

                -- Transmit UART frame:
                when SEND_BYTE =>
                    if baud_counter = CLKS_PER_BIT - 1 then -- is it time to sent the next character?
                        baud_counter <= 0;

                        if bit_index = 9 then -- if all bits are sent
                            if char_index = 47 then -- if all characters have been sent
                                -- Go back to waiting:
                                char_index <= 0;
                                state <= IDLE;
                            else -- if not all characters have been sent
                                -- Go to the next character:
                                char_index <= char_index + 1;
                                bit_index  <= 0;
                                state <= LOAD_BYTE;
                            end if;
                        else -- if not all bits are sent
                            -- Push bits forward in buffer:
                            tx_buffer <= '1' & tx_buffer(9 downto 1);
                            bit_index <= bit_index + 1;
                        end if;

                    else -- if baud_counter hasn't reached max:
                        baud_counter <= baud_counter + 1;
                    end if;
            end case;

        end if;
    end process;

end Behavioral;