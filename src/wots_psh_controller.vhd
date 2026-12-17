library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity wots_psh_controller is
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           en : in STD_LOGIC;
           core_done : in STD_LOGIC;
           trng_puf_config : in STD_LOGIC_VECTOR (1 downto 0);
           seed : in STD_LOGIC_VECTOR (159 downto 0);
           ext_key : in STD_LOGIC_VECTOR (247 downto 0);
           const_key : in STD_LOGIC_VECTOR (247 downto 0);
           trv_keys : out STD_LOGIC_VECTOR (159 downto 0);
           key : out STD_LOGIC_VECTOR (247 downto 0);
           ciphertext_register_parallel_enable : out STD_LOGIC;
           core_rst : out STD_LOGIC;
           done : out STD_LOGIC;
           trigger : out STD_LOGIC);
end wots_psh_controller;

architecture Behavioral of wots_psh_controller is

    component es_trng is
        Generic (bits : INTEGER := 128;
                 ro1length : INTEGER := 1;
                 ro2length : INTEGER := 3;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component ro_puf is
        Generic (bits : INTEGER := 128;
                 parallel : INTEGER := 32;
                 rolength : INTEGER := 1;
                 cycles : INTEGER := 3000;
                 factor : INTEGER := 3);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               outpt : out STD_LOGIC_VECTOR (bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    signal wots_estrng_rst, wots_estrng_en, wots_estrng_done, wots_estrng1_done, wots_estrng2_done : STD_LOGIC;
    signal wots_ropuf_rst, wots_ropuf_en, wots_ropuf_done : STD_LOGIC;
    signal wots_estrng1_outpt, wots_estrng2_outpt : STD_LOGIC_VECTOR (79 downto 0);
    signal wots_ropuf_outpt : STD_LOGIC_VECTOR (63 downto 0);
    signal puf_key : STD_LOGIC_VECTOR (247 downto 0);

    type states is (S_RESET, S_TRNG, S_PUF, S_COMPUTE, S_OUTPT, S_DONE);
    signal state : states;

begin

    -- Edge-Sampling based True Random Number Generators
    ESTRNG1: es_trng Generic Map (80, 23, 25, 7) Port Map (clk, wots_estrng_rst, wots_estrng_en, wots_estrng1_outpt, wots_estrng1_done);
    ESTRNG2: es_trng Generic Map (80, 23, 25, 7) Port Map (clk, wots_estrng_rst, wots_estrng_en, wots_estrng2_outpt, wots_estrng2_done);
    wots_estrng_done <= wots_estrng1_done AND wots_estrng2_done;

    -- Ring Oscillator based Physically Unclonable Function
    ROPUF1: ro_puf Generic Map (64, 4, 47, 16383, 7) Port Map (clk, wots_ropuf_rst, wots_ropuf_en, wots_ropuf_outpt, wots_ropuf_done);
    PUFKEY: for i in 0 to 7 generate
        puf_key(31*i+30 downto 31*i+8) <= const_key(31*i+30 downto 31*i+8);
        puf_key(31*i+7 downto 31*i) <= wots_ropuf_outpt(8*i+7 downto 8*i);
    end generate;

    -- State Machine
    FSM: process(clk)
        variable counter : integer range 0 to 7;
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                wots_estrng_rst                         <= '0';
                wots_estrng_en                          <= '0';
                wots_ropuf_rst                          <= '0';
                wots_ropuf_en                           <= '0';
                trv_keys                                <= (others => '0');
                key                                     <= (others => '0');
                ciphertext_register_parallel_enable     <= '0';
                core_rst                                <= '0';
                done                                    <= '0';
                trigger                                 <= '0';
                counter                                 := 0;
                state                                   <= S_RESET;
            else
                if (en = '1') then
                    case state is

                        when S_RESET =>         core_rst                                <= '1';
                                                wots_estrng_rst                         <= '1';
                                                wots_ropuf_rst                          <= '1';
                                                counter                                 := counter + 1;
                                                if (counter = 7) then
                                                    counter                             := 0;
                                                    if (trng_puf_config /= "00") then
                                                        state                           <= S_TRNG;
                                                    else
                                                        trv_keys                        <= seed;
                                                        key                             <= ext_key;
                                                        state                           <= S_COMPUTE;
                                                    end if;
                                                end if;

                        when S_TRNG =>          wots_estrng_rst                         <= '0';
                                                wots_estrng_en                          <= '1';
                                                if (wots_estrng_done = '1') then
                                                    wots_estrng_en                      <= '0';
                                                    trv_keys                            <= wots_estrng1_outpt & wots_estrng2_outpt;
                                                    if (trng_puf_config(0) = '1') then
                                                        state                           <= S_PUF;
                                                    else
                                                        key                             <= ext_key;
                                                        state                           <= S_COMPUTE;
                                                    end if;
                                                end if;

                        when S_PUF =>           wots_ropuf_rst                          <= '0';
                                                wots_ropuf_en                           <= '1';
                                                if (wots_ropuf_done = '1') then
                                                    wots_ropuf_en                       <= '0';
                                                    key                                 <= puf_key;
                                                    state                               <= S_COMPUTE;
                                                end if;

                        when S_COMPUTE =>       core_rst                                <= '0';
                                                trigger                                 <= '1';
                                                if (core_done = '1') then
                                                    trigger                             <= '0';
                                                    state                               <= S_OUTPT;
                                                end if;

                        when S_OUTPT =>         ciphertext_register_parallel_enable     <= '1';
                                                counter                                 := counter + 1;
                                                if (counter = 3) then
                                                    counter                             := 0;
                                                    state                               <= S_DONE;
                                                end if;

                        when S_DONE =>          ciphertext_register_parallel_enable     <= '0';
                                                done                                    <= '1';

                    end case;
                end if;
            end if;
        end if;
    end process;

end Behavioral;
