library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

package threshold is
       
    constant T_VARIANCE_LOW : unsigned(31 downto 0) :=
    to_unsigned(12800, 32);
    constant T_MEAN     : natural := 12800;
    constant T_CREST2   : natural := 3099;
    constant T_MSD      : natural := 3840;
    constant T_KURTOSIS : natural := 538;

end package threshold;