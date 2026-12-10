library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity error_identification is
    Port (
        fault_flags       : in  STD_LOGIC_VECTOR(3 downto 0);
        measurement_valid : in  STD_LOGIC;
        fault_type        : out STD_LOGIC_VECTOR(2 downto 0)
    );
end error_identification;

architecture Behavioral of error_identification is

begin

    process(fault_flags, measurement_valid)
    begin

        if measurement_valid = '0' then

            -- Invalid measurement
            fault_type <= "101";

        else

            case fault_flags is

                -- Healthy motor
                when "0000" =>
                    fault_type <= "000";

                -- Stator fault
                when "0001" =>
                    fault_type <= "011";

                -- Brush fault
                when "0010" =>
                    fault_type <= "001";

                -- Misalignment
                when "1101" | "1111" =>
                    fault_type <= "010";

                -- Unknown motor fault
                when others =>
                    fault_type <= "100";

            end case;

        end if;

    end process;

end Behavioral;