library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity TB_Cloneless_WOTS_pSquare_hash_kRED is
end TB_Cloneless_WOTS_pSquare_hash_kRED;

architecture Behavioral of TB_Cloneless_WOTS_pSquare_hash_kRED is

    component Cloneless is
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read : in STD_LOGIC;
               write : in STD_LOGIC;
               address : in STD_LOGIC_VECTOR (2 downto 0);
               data_in : in STD_LOGIC_VECTOR (15 downto 0);
               data_out : out STD_LOGIC_VECTOR (30 downto 0);
               trigger : out STD_LOGIC);
    end component;
    
    type states is (S_RESET, S_CONFIG, S_KEY, S_SEED, S_STARTCORE, S_READSTATUS, S_ADDRCHANGE, S_READRESULT, S_CHECK, S_FINAL);
    signal state : states := S_RESET;
    
    signal clk, rst, read, write, trigger, pkswitch : STD_LOGIC;
    signal address : STD_LOGIC_VECTOR (2 downto 0);
    signal data_in : STD_LOGIC_VECTOR (15 downto 0);
    signal data_out : STD_LOGIC_VECTOR (30 downto 0);
    signal key : STD_LOGIC_VECTOR (255 downto 0);
    signal seed : STD_LOGIC_VECTOR (159 downto 0);
    signal signature : STD_LOGIC_VECTOR (3843 downto 0);
    constant clk_period : time := 10 ns;
    
begin
    
    -- Unit Under Test
    UUT: Cloneless Port Map (clk, rst, read, write, address, data_in, data_out, trigger);
    
    -- Test Vector
    key         <= x"0086C9A0908F852319BB0251103FED9A07E002D77460F6C45F6B3931FCC310A4";
    seed        <= x"C4C1E9A9DB026CCA5B1F2835A77D200C2F1197C4";
    
    -- Clock Process
    clk_proc: process
    begin
        clk <= '0';
        wait for clk_period/2;
        clk <= '1';
        wait for clk_period/2;
    end process;
    
    -- Stimulation Process
    stim_proc: process(clk)
        variable counter : integer range 0 to 124;
    begin
        if rising_edge(clk) then
            case state is

                when S_RESET =>         rst                                     <= '1';
                                        read                                    <= '0';
                                        write                                   <= '0';
                                        address                                 <= "000";
                                        data_in                                 <= x"0000";
                                        signature                               <= (others => '0');
                                        pkswitch                                <= '0';
                                        counter                                 := 0;
                                        state                                   <= S_CONFIG;

                when S_CONFIG =>        rst                                     <= '0';
                                        write                                   <= '1';
                                        data_in                                 <= "0000000000" & "100000" OR ("00000000000000" & pkswitch & '1');
                                        state                                   <= S_KEY;

                when S_KEY =>           address                                 <= "010";
                                        data_in                                 <= key(255-counter*16 downto 240-counter*16);
                                        counter                                 := counter + 1;
                                        if (counter = 16) then
                                            counter                             := 0;
                                            state                               <= S_SEED;
                                        end if;

                when S_SEED =>          address                                 <= "011";
                                        data_in                                 <= seed(159-counter*16 downto 144-counter*16);
                                        counter                                 := counter + 1;
                                        if (counter = 10) then
                                            counter                             := 0;
                                            state                               <= S_STARTCORE;
                                        end if;

                when S_STARTCORE =>     address                                 <= "000";
                                        data_in                                 <= "0000000000" & "010000" OR ("00000000000000" & pkswitch & '1');
                                        state                                   <= S_READSTATUS;

                when S_READSTATUS =>    read                                    <= '1';
                                        write                                   <= '0';
                                        address                                 <= "100";
                                        if (data_out(30) = '1') then
                                            state                               <= S_ADDRCHANGE;
                                        end if;

                when S_ADDRCHANGE =>    address                                 <= "101";
                                        state                                   <= S_READRESULT;

                when S_READRESULT =>    signature(3843-counter*31 downto 3813-counter*31) <= data_out;
                                        counter                                 := counter + 1;
                                        if (counter = 124) then
                                            counter                             := 0;
                                            state                               <= S_CHECK;
                                        end if;

                when S_CHECK =>         read                                    <= '0';
                                        address                                 <= "000";
                                        data_in                                 <= x"0000";
                                        if (pkswitch = '0' AND signature = x"C8665D62447874C7140B0EA5E9C7448C5EFA4964A726808E3988B44909A681F0BD4C0876C2220855673662B08958D1F5327B4756EDB2D12A6468C37C39B89B2A79922FA2DE51045762E21E978801856CBCA6942882AA6AF6AC545E28E3CFB22839495BA8A2EF3FB5EA09095488EF62A52A250D6972C97B21B16A7196A4592E161167ACFF8A8C52D8EF20D99E36B5053AA7A7CC09619C6F639E812DA1AA553BDEBA6D32606F149CD211BF287790AE68A3808A4530280A2F19422978AA4B5C3BC5A73C5B8349A0309758DCCEEFFFF76809FE33C8E9DCE17B900BE7AF16844AA963970D86AF854755BBA6FAB2A842CCC1BD5B97DCD9F24D33CAF73B4CA6C69D8D6B2020885F73A88DD6D9726A9C8A0C4AE0BD54194D51D4067E7D592CE468BEC822AFB94C2C17D4749BAA8D8CD2F29643295A813534B28CC153DD5FBAD152B10D18420AE6C4CE3960CD901801F6963FCD7F97068143F11934B21899ADC7A3C30EE1DA54D5F06A8A34980A48C566082ECAC6B27EDBC3C43398BDE804D6328DE45A4DA48EB9B232DD88EB76953FB18F652AAAA436629E17BA200FD7C0BF2C6948001EEC476BD0A4EAB5B9E8C4E3A60ACD4F006FAF967CCF0B434AF73CCFCEC3B7AA9238B2724B2F04AB3B6FBFAA3269959EE4ACB88138777C29B8530740DC85BBD1D8C") then
                                            report "SUCCESS";
                                        elsif (pkswitch = '1' AND signature = x"8A1A3F35BE854F7838AC87A34D0ECA2C5EFA4964A726808E3988B44909A6812A7613BE50481330B608F03D5B5F19563D2AD2B6B18BE1CA1DB24EBA31B14BDC32CE63AF8151F62FC53E8570605089880DB2F8B0500FBA8A8B359303384EA6B985CC364227F29D4A82E2EDB6FCC5BA48771E052EE8BE6DF94AB3A1CF3A774A973D703E5F2A7B1FD174E18E98643A3B12D1C2BD98CABD64A96AC4BA5BD76A0372837CCBE63B3781DD56991F5C79567E0DF181C1B1EBE1E444D2A9559D87BA7C969222FEA36D9150E9AB4A3CA8C8BD931CB06BA41448C2DE58A51EBE006B775E20B7F608924EFB1612AEF365055719CBA92F6940F852CA34B59A9C376D32B4FD74E2140D7419A2B7AED791BF93B0B6F8208C984A52609E255030075EE09C1C460D3DE7874A27E124422523BF2FBC5843795667E68ED10B46D6B704D2F67EA0F420EA043D38BF3F1C10469A880A2E90BF95A5277BC4C1DE2CDC1D43C459A76425D2BD42BA2821A48FF85EF8FFBD5D07A5F9008CD8E6D464672D0A35ED7A0692318B7AF0B0F18232DD88EB76953FB18F652AAAA436627F06CE8FDD546EF7ACDAE21CA0022F91EAA1A618F8C1C5E316CA945CBED2BF6ED7EF7070B81194F68C393DF7723E4750A2B8A6F51A12CC1CB8DE8F7B9B607930A3F7505794F38D5A57A694A4FF2") then
                                            report "SUCCESS";
                                        else
                                            report "FAILURE";
                                        end if;
                                        state                                   <= S_FINAL;

                when S_FINAL =>         rst                                     <= '1';
                                        read                                    <= '0';
                                        write                                   <= '0';
                                        address                                 <= "000";
                                        data_in                                 <= x"0000";
                                        signature                               <= (others => '0');
                                        counter                                 := 0;
                                        if (pkswitch = '0') then
                                            pkswitch                            <= '1';
                                            state                               <= S_CONFIG;
                                        end if;

            end case;
        end if;
    end process;

end Behavioral;
