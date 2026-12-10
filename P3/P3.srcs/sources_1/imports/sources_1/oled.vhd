library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.symbols_pkg.ALL;

entity oled_top is

    generic (
        CLK_HZ     : integer := 12_000_000;
        I2C_ADDR   : STD_LOGIC_VECTOR(6 downto 0)
                     := "0111100";
        COL_OFFSET : integer := 0
    );

    port (
        clk        : in    STD_LOGIC;
        pin_ok     : in    STD_LOGIC;
        pin_motor  : in    STD_LOGIC;
        pin_sensor : in    STD_LOGIC;
        fault_type : in    STD_LOGIC_VECTOR(2 downto 0);
        scl        : inout STD_LOGIC;
        sda        : inout STD_LOGIC
    );

end oled_top;

architecture rtl of oled_top is

    ----------------------------------------
    -- Display ROM
    -- 4096 x 8 bit
    ----------------------------------------
    signal screen_rom : oled_rom_t := OLED_ROM_INIT;

    attribute rom_style : string;

    attribute rom_style of screen_rom : signal
        is "block";

    signal rom_addr : integer range 0 to 4095 := 0;

    signal rom_data : STD_LOGIC_VECTOR(7 downto 0)
        := (others => '0');

    ----------------------------------------
    -- Display initialization commands
    ----------------------------------------
    type cmd_rom_t is array (0 to 22)
        of STD_LOGIC_VECTOR(7 downto 0);

    constant INIT_CMDS : cmd_rom_t := (

        x"AE",          -- Display off
        x"D5", x"80",   -- Clock divide
        x"A8", x"3F",   -- Multiplex
        x"D3", x"00",   -- Display offset
        x"40",          -- Start line
        x"AD", x"8B",   -- Charge pump
        x"A1",          -- Segment remap
        x"C8",          -- COM scan direction
        x"DA", x"12",   -- COM pins
        x"81", x"CF",   -- Contrast
        x"D9", x"22",   -- Precharge
        x"DB", x"35",   -- VCOM deselect
        x"A4",          -- Follow RAM
        x"A6",          -- Normal display
        x"AF"           -- Display on

    );

    ----------------------------------------
    -- Input synchronization and debounce
    ----------------------------------------
    signal raw : STD_LOGIC_VECTOR(5 downto 0);

    signal sync0 : STD_LOGIC_VECTOR(5 downto 0)
        := (others => '0');

    signal sync1 : STD_LOGIC_VECTOR(5 downto 0)
        := (others => '0');

    signal stable : STD_LOGIC_VECTOR(5 downto 0)
        := (others => '0');

    signal deb_cnt : unsigned(16 downto 0)
        := (others => '0');

    signal sel : STD_LOGIC_VECTOR(2 downto 0);

    signal shown : STD_LOGIC_VECTOR(2 downto 0)
        := "101";

    ----------------------------------------
    -- I2C bit engine
    ----------------------------------------
    constant TICK_DIV : integer :=
        CLK_HZ / 400_000;

    constant CMD_START : STD_LOGIC_VECTOR(1 downto 0)
        := "00";

    constant CMD_STOP : STD_LOGIC_VECTOR(1 downto 0)
        := "01";

    constant CMD_BYTE : STD_LOGIC_VECTOR(1 downto 0)
        := "10";

    type eng_t is (
        E_IDLE,
        E_START,
        E_STOP,
        E_BYTE
    );

    signal eng : eng_t := E_IDLE;

    signal ph : integer range 0 to 3 := 0;

    signal bitcnt : integer range 0 to 8 := 0;

    signal sh : STD_LOGIC_VECTOR(7 downto 0)
        := (others => '0');

    signal scl_o : STD_LOGIC := '1';
    signal sda_o : STD_LOGIC := '1';

    signal tick : STD_LOGIC := '0';

    signal tcnt : integer range
        0 to TICK_DIV - 1 := 0;

    signal req : STD_LOGIC := '0';

    signal cmd : STD_LOGIC_VECTOR(1 downto 0)
        := CMD_START;

    signal data : STD_LOGIC_VECTOR(7 downto 0)
        := (others => '0');

    ----------------------------------------
    -- Display state machine
    ----------------------------------------
    type st_t is (

        ST_WAIT,

        ST_INIT_START,
        ST_INIT_ADDR,
        ST_INIT_CTRL,
        ST_INIT_CMDS,
        ST_INIT_STOP,

        ST_PG_START,
        ST_PG_ADDR,
        ST_PG_CTRL,
        ST_PG_B0,
        ST_PG_LO,
        ST_PG_HI,
        ST_PG_STOP,

        ST_D_START,
        ST_D_ADDR,
        ST_D_CTRL,
        ST_D_DATA,
        ST_D_STOP,

        ST_DONE

    );

    signal st : st_t := ST_WAIT;

    signal wait_cnt : integer range
        0 to CLK_HZ / 10 := 0;

    signal idx : integer range 0 to 22 := 0;

    signal page : integer range 0 to 7 := 0;

    signal col : integer range 0 to 131 := 0;

    constant ADDR_W : STD_LOGIC_VECTOR(7 downto 0)
        := I2C_ADDR & '0';

begin

    ----------------------------------------
    -- Open-drain I2C outputs
    ----------------------------------------
    scl <= '0' when scl_o = '0' else 'Z';

    sda <= '0' when sda_o = '0' else 'Z';

    ----------------------------------------
    -- Combine status signals and fault type
    ----------------------------------------
    raw <= pin_sensor & pin_motor &
           pin_ok & fault_type;

    ----------------------------------------
    -- Synchronization and debounce
    ----------------------------------------
    process(clk)

    begin

        if rising_edge(clk) then

            sync0 <= raw;
            sync1 <= sync0;

            if sync1 = stable then

                deb_cnt <= (others => '0');

            elsif deb_cnt(16) = '1' then

                stable <= sync1;

                deb_cnt <= (others => '0');

            else

                deb_cnt <= deb_cnt + 1;

            end if;

        end if;

    end process;

    ----------------------------------------
    -- Select display image
    --
    -- 000 = OK
    -- 001 = Brush fault
    -- 010 = Misalignment
    -- 011 = Stator fault
    -- 100 = Unknown motor fault
    -- 101 = Sensor fault
    ----------------------------------------
    process(stable)

    begin

        -- Sensor fault has highest priority
        if stable(5) = '1' or
           stable(5 downto 3) = "000" then

            sel <= "101";

        -- Motor fault
        elsif stable(4) = '1' then

            case stable(2 downto 0) is

                when "001" | "010" | "011" | "100" =>

                    sel <= stable(2 downto 0);

                when others =>

                    sel <= "100";

            end case;

        -- Healthy motor
        else

            sel <= "000";

        end if;

    end process;

    ----------------------------------------
    -- Calculate display ROM address
    --
    -- Pages 0-5: Motor symbol
    -- Pages 6-7: Fault text
    ----------------------------------------
    process(shown, page, col)

        variable a : integer range 0 to 4095;

    begin

        a := page * 128 + (col mod 128);

        case shown is

            -- OK symbol
            when "000" =>

                null;

            -- Motor symbol and fault text
            when "001" | "010" | "011" | "100" =>

                if page < 6 then

                    a := 1024 + a;

                else

                    a := 3072
                         + (to_integer(unsigned(shown)) - 1)
                         * 256
                         + (page - 6) * 128
                         + (col mod 128);

                end if;

            -- Sensor fault symbol
            when others =>

                a := 2048 + a;

        end case;

        rom_addr <= a;

    end process;

    ----------------------------------------
    -- Synchronous ROM read
    ----------------------------------------
    process(clk)

    begin

        if rising_edge(clk) then

            rom_data <= screen_rom(rom_addr);

        end if;

    end process;

    ----------------------------------------
    -- I2C tick generator
    ----------------------------------------
    process(clk)

    begin

        if rising_edge(clk) then

            if tcnt = TICK_DIV - 1 then

                tcnt <= 0;
                tick <= '1';

            else

                tcnt <= tcnt + 1;
                tick <= '0';

            end if;

        end if;

    end process;

    ----------------------------------------
    -- I2C engine
    ----------------------------------------
    process(clk)

    begin

        if rising_edge(clk) then

            if eng = E_IDLE then

                if req = '1' then

                    ph <= 0;

                    case cmd is

                        when CMD_START =>

                            eng <= E_START;

                        when CMD_STOP =>

                            eng <= E_STOP;

                        when others =>

                            eng <= E_BYTE;
                            sh <= data;
                            bitcnt <= 0;

                    end case;

                end if;

            elsif tick = '1' then

                if ph = 3 then

                    ph <= 0;

                else

                    ph <= ph + 1;

                end if;

                case eng is

                    ----------------------------
                    -- I2C start condition
                    ----------------------------
                    when E_START =>

                        case ph is

                            when 0 =>

                                sda_o <= '1';

                            when 1 =>

                                scl_o <= '1';

                            when 2 =>

                                sda_o <= '0';

                            when others =>

                                scl_o <= '0';
                                eng <= E_IDLE;

                        end case;

                    ----------------------------
                    -- I2C stop condition
                    ----------------------------
                    when E_STOP =>

                        case ph is

                            when 0 =>

                                sda_o <= '0';

                            when 1 =>

                                scl_o <= '1';

                            when 2 =>

                                sda_o <= '1';

                            when others =>

                                eng <= E_IDLE;

                        end case;

                    ----------------------------
                    -- Transmit I2C byte
                    ----------------------------
                    when E_BYTE =>

                        case ph is

                            when 0 =>

                                scl_o <= '0';

                                if bitcnt < 8 then

                                    sda_o <= sh(7);

                                else

                                    -- ACK slot
                                    sda_o <= '1';

                                end if;

                            when 1 =>

                                scl_o <= '1';

                            when 2 =>

                                null;

                            when others =>

                                scl_o <= '0';

                                sh <= sh(6 downto 0) & '0';

                                if bitcnt = 8 then

                                    eng <= E_IDLE;

                                else

                                    bitcnt <= bitcnt + 1;

                                end if;

                        end case;

                    when others =>

                        null;

                end case;

            end if;

        end if;

    end process;

    ----------------------------------------
    -- OLED display state machine
    ----------------------------------------
    process(clk)

        procedure issue(
            c : in STD_LOGIC_VECTOR(1 downto 0);
            d : in STD_LOGIC_VECTOR(7 downto 0)
        ) is

        begin

            cmd <= c;
            data <= d;
            req <= '1';

        end procedure;

    begin

        if rising_edge(clk) then

            if req = '1' then

                req <= '0';

            else

                case st is

                    ----------------------------
                    -- Startup delay
                    ----------------------------
                    when ST_WAIT =>

                        if wait_cnt = CLK_HZ / 10 then

                            st <= ST_INIT_START;

                        else

                            wait_cnt <= wait_cnt + 1;

                        end if;

                    ----------------------------
                    -- Wait for display change
                    ----------------------------
                    when ST_DONE =>

                        if sel /= shown then

                            shown <= sel;

                            page <= 0;

                            st <= ST_PG_START;

                        end if;

                    when others =>

                        if eng = E_IDLE then

                            case st is

                                ----------------
                                -- Initialize OLED
                                ----------------
                                when ST_INIT_START =>

                                    issue(CMD_START, x"00");

                                    shown <= sel;

                                    st <= ST_INIT_ADDR;

                                when ST_INIT_ADDR =>

                                    issue(CMD_BYTE, ADDR_W);

                                    st <= ST_INIT_CTRL;

                                when ST_INIT_CTRL =>

                                    issue(CMD_BYTE, x"00");

                                    idx <= 0;

                                    st <= ST_INIT_CMDS;

                                when ST_INIT_CMDS =>

                                    issue(
                                        CMD_BYTE,
                                        INIT_CMDS(idx)
                                    );

                                    if idx = 22 then

                                        st <= ST_INIT_STOP;

                                    else

                                        idx <= idx + 1;

                                    end if;

                                when ST_INIT_STOP =>

                                    issue(CMD_STOP, x"00");

                                    page <= 0;

                                    st <= ST_PG_START;

                                ----------------
                                -- Set page and column
                                ----------------
                                when ST_PG_START =>

                                    issue(CMD_START, x"00");

                                    st <= ST_PG_ADDR;

                                when ST_PG_ADDR =>

                                    issue(CMD_BYTE, ADDR_W);

                                    st <= ST_PG_CTRL;

                                when ST_PG_CTRL =>

                                    issue(CMD_BYTE, x"00");

                                    st <= ST_PG_B0;

                                when ST_PG_B0 =>

                                    issue(
                                        CMD_BYTE,
                                        std_logic_vector(
                                            to_unsigned(
                                                16#B0# + page,
                                                8
                                            )
                                        )
                                    );

                                    st <= ST_PG_LO;

                                when ST_PG_LO =>

                                    issue(
                                        CMD_BYTE,
                                        std_logic_vector(
                                            to_unsigned(
                                                COL_OFFSET mod 16,
                                                8
                                            )
                                        )
                                    );

                                    st <= ST_PG_HI;

                                when ST_PG_HI =>

                                    issue(CMD_BYTE, x"10");

                                    st <= ST_PG_STOP;

                                when ST_PG_STOP =>

                                    issue(CMD_STOP, x"00");

                                    st <= ST_D_START;

                                ----------------
                                -- Send display data
                                ----------------
                                when ST_D_START =>

                                    issue(CMD_START, x"00");

                                    st <= ST_D_ADDR;

                                when ST_D_ADDR =>

                                    issue(CMD_BYTE, ADDR_W);

                                    st <= ST_D_CTRL;

                                when ST_D_CTRL =>

                                    issue(CMD_BYTE, x"40");

                                    col <= 0;

                                    st <= ST_D_DATA;

                                when ST_D_DATA =>

                                    if col < 128 then

                                        issue(
                                            CMD_BYTE,
                                            rom_data
                                        );

                                    else

                                        issue(
                                            CMD_BYTE,
                                            x"00"
                                        );

                                    end if;

                                    if col = 131 then

                                        st <= ST_D_STOP;

                                    else

                                        col <= col + 1;

                                    end if;

                                when ST_D_STOP =>

                                    issue(CMD_STOP, x"00");

                                    if page = 7 then

                                        st <= ST_DONE;

                                    else

                                        page <= page + 1;

                                        st <= ST_PG_START;

                                    end if;

                                when others =>

                                    null;

                            end case;

                        end if;

                end case;

            end if;

        end if;

    end process;

end rtl;