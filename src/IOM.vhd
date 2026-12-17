library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity IOM is
    Generic (bits : INTEGER := 31;
             n : INTEGER := 8);
    Port ( state_inpt : in UNSIGNED (n*bits-1 downto 0);
           state_outpt : out UNSIGNED (n*bits-1 downto 0));
end IOM;

architecture Behavioral of IOM is

    component AddModMersenne is
        Generic ( bits : INTEGER := 7);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;
    
    signal interm : UNSIGNED ((n/2)*bits-1 downto 0);
    
begin

    IOM_Mult : for i in 0 to (n/2-1) generate
        ADD1: AddModMersenne Generic Map (bits) Port Map (state_inpt((n-i)*bits-1 downto (n-i-1)*bits), state_inpt((n/2-i)*bits-1 downto (n/2-i-1)*bits), interm((i+1)*bits-1 downto i*bits));
        ADD2: AddModMersenne Generic Map (bits) Port Map (interm((i+1)*bits-1 downto i*bits), state_inpt((n-i)*bits-1 downto (n-i-1)*bits), state_outpt((n/2+i+1)*bits-1 downto (n/2+i)*bits));
        state_outpt((i+1)*bits-1 downto i*bits) <= interm((i+1)*bits-1 downto i*bits);
    end generate;

end Behavioral;
