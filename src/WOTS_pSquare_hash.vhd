library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity WOTS_pSquare_hash is
    Generic (bits : INTEGER := 31;
             n : INTEGER := 8;
             d : INTEGER := 2);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           read_inpt : in STD_LOGIC;
           coefficients : in UNSIGNED (d*bits-1 downto 0);
           coef0_inverse : in UNSIGNED (bits-1 downto 0);
           msg : in UNSIGNED ((n*bits)/2-1 downto 0);
           sk : in UNSIGNED ((d*n*bits)/2-1 downto 0);
           fresh_randomness : in UNSIGNED (d*(d-1)*bits-1 downto 0);
           sig_shift : in STD_LOGIC := '0';
           sig : out UNSIGNED (((n*bits)/8)*((d*n*bits)/2)-1 downto 0);
           done : out STD_LOGIC);
end WOTS_pSquare_hash;

architecture Behavioral of WOTS_pSquare_hash is

    component pSquare_hash is
        Generic (bits : INTEGER := 31;
                 n : INTEGER := 24;
                 d : INTEGER := 4;
                 tau : INTEGER := 48);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               read_inpt : in STD_LOGIC;
               coefficients : in UNSIGNED (d*bits-1 downto 0);
               coef0_inverse : in UNSIGNED (bits-1 downto 0);
               perm_inpt : in UNSIGNED (d*n*bits-1 downto 0);
               tweak_inpt : in UNSIGNED (tau*bits-1 downto 0);
               fresh_randomness : in UNSIGNED (d*(d-1)*bits-1 downto 0);
               perm_outpt : out UNSIGNED (d*n*bits-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component MulModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;

    constant tau : INTEGER := 0;
    constant chains : INTEGER := (n*bits)/8;
    constant keybits : INTEGER := (d*n*bits)/2;
    constant cycles : INTEGER := 52*n;
    
    type state_type is (FLUSH, GAP, LOAD_A, LOAD_B, RUN, FINISH);
    signal state : state_type;
    
    signal perm_inpt, perm_outpt : UNSIGNED (d*n*bits-1 downto 0);
    signal tweak_inpt : UNSIGNED (tau*bits-1 downto 0);
    signal lane_a, lane_inpt, rate_outpt : UNSIGNED (keybits-1 downto 0);
    signal sig_reg : UNSIGNED (chains*keybits-1 downto 0);
    signal msg_reg : UNSIGNED ((n*bits)/2-1 downto 0);
    signal capa_c, capa_scaled : UNSIGNED (bits-1 downto 0);
    signal kc, np : INTEGER range 0 to chains;
    signal ca, rot_ofs, wr_a_slot, rd_a_slot : INTEGER range 0 to chains-1;
    signal ra : INTEGER range 0 to 16;
    signal ps_rst, ps_read, ps_done, sub_a, wr_a, rd_a, req_w, rot_en, slot_we, doneflag : STD_LOGIC;

begin

    -- Hash Function
    HASH: pSquare_hash Generic Map (bits, n, d, tau) Port Map (clk, ps_rst, ps_read, coefficients, coef0_inverse, perm_inpt, tweak_inpt, fresh_randomness, perm_outpt, ps_done);
    ps_rst <= '1' when (rst = '1' OR state /= RUN) else '0';
    ps_read <= '1' when (state = LOAD_A OR state = LOAD_B) else '0';

    -- Sponge Input and Output
    lane_inpt <= lane_a when (state = LOAD_A) else (others => '0');
    capa_c <= to_unsigned(1, bits) when (state = LOAD_A AND sub_a = '1') else to_unsigned(ca+2, bits) when (state = LOAD_A) else (others => '0');
    MUL1: MulModMersenne Generic Map (bits) Port Map (capa_c, coef0_inverse, capa_scaled);
    Sponge: for j in 0 to d-1 generate
        perm_inpt((j*n+n/2)*bits-1 downto j*n*bits) <= lane_inpt((j+1)*(n/2)*bits-1 downto j*(n/2)*bits);
        rate_outpt((j+1)*(n/2)*bits-1 downto j*(n/2)*bits) <= perm_outpt((j*n+n/2)*bits-1 downto j*n*bits);
        CAP0: if j = 0 generate
            perm_inpt((n/2+1)*bits-1 downto (n/2)*bits) <= capa_scaled;
            perm_inpt(n*bits-1 downto (n/2+1)*bits) <= (others => '0');
        end generate;
        CAPJ: if j > 0 generate
            perm_inpt((j+1)*n*bits-1 downto (j*n+n/2)*bits) <= (others => '0');
        end generate;
    end generate;

    -- Signature Ring Access
    req_w <= '1' when (wr_a = '1' AND sub_a = '0') else '0';
    rot_en <= '1' when ((doneflag = '0' AND (wr_a = '1' OR rd_a = '1' OR (state = FINISH AND rot_ofs /= 0))) OR (doneflag = '1' AND sig_shift = '1')) else '0';
    slot_we <= '1' when (wr_a = '1' AND wr_a_slot = rot_ofs) else '0';
    SIGs: for s in 0 to chains-1 generate
        SIGd: for j in 0 to d-1 generate
            sig((j*chains+s+1)*((n*bits)/2)-1 downto (j*chains+s)*((n*bits)/2)) <= sig_reg(s*keybits+(j+1)*((n*bits)/2)-1 downto s*keybits+j*((n*bits)/2));
        end generate;
    end generate;

    -- State Machine
    FSM: process(clk)
        variable cnt : INTEGER range 0 to cycles+1;
        variable v_kc, v_np : INTEGER range 0 to chains;
        variable v_start : STD_LOGIC;
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                if (read_inpt = '1') then
                    msg_reg                                                 <= msg;
                    lane_a                                                  <= sk;
                end if;
                state                                                       <= GAP;
                sub_a                                                       <= '1';
                kc                                                          <= 0;
                np                                                          <= 0;
                wr_a                                                        <= '0';
                rd_a                                                        <= '0';
                rot_ofs                                                     <= 0;
                cnt                                                         := 0;
                doneflag                                                    <= '0';
            else
                if (rot_en = '1') then
                    sig_reg((chains-1)*keybits-1 downto 0)                  <= sig_reg(chains*keybits-1 downto keybits);
                    if (slot_we = '1') then
                        sig_reg(chains*keybits-1 downto (chains-1)*keybits) <= lane_a;
                    else
                        sig_reg(chains*keybits-1 downto (chains-1)*keybits) <= sig_reg(keybits-1 downto 0);
                    end if;
                    if (slot_we = '1') then
                        wr_a                                                <= '0';
                    end if;
                    if (rot_ofs = chains-1) then
                        rot_ofs                                             <= 0;
                    else
                        rot_ofs                                             <= rot_ofs + 1;
                    end if;
                end if;
                case state is
                    when FLUSH =>
                        if (cnt = 3) then
                            state                                           <= GAP;
                        else
                            cnt                                             := cnt + 1;
                        end if;
                    when GAP =>
                        if (req_w = '0') then
                            if (rd_a = '1' AND rd_a_slot = rot_ofs) then
                                lane_a                                      <= sig_reg(keybits-1 downto 0);
                                rd_a                                        <= '0';
                            end if;
                            if (rd_a = '0') then
                                state                                       <= LOAD_A;
                            end if;
                        end if;
                    when LOAD_A =>
                        state                                               <= LOAD_B;
                    when LOAD_B =>
                        cnt                                                 := 0;
                        state                                               <= RUN;
                    when RUN =>
                        if (cnt = cycles) then
                            lane_a                                          <= rate_outpt;
                        end if;
                        if (cnt < cycles+1) then
                            cnt                                             := cnt + 1;
                        end if;
                        if (ps_done = '1') then
                            v_kc                                            := kc;
                            v_np                                            := np;
                            v_start                                         := '0';
                            if (sub_a = '1') then
                                v_kc                                        := kc + 1;
                                wr_a                                        <= '1';
                                wr_a_slot                                   <= kc;
                                if (v_kc = chains) then
                                    sub_a                                   <= '0';
                                    v_start                                 := '1';
                                end if;
                            elsif (ra = 1) then
                                wr_a                                        <= '1';
                                wr_a_slot                                   <= ca;
                                v_start                                     := '1';
                            else
                                ra                                          <= ra - 1;
                            end if;
                            cnt                                             := 0;
                            state                                           <= FLUSH;
                            if (v_start = '1') then
                                if (v_np < chains) then
                                    ca                                      <= v_np;
                                    ra                                      <= to_integer(msg_reg(4*v_np+3 downto 4*v_np)) + 1;
                                    rd_a                                    <= '1';
                                    rd_a_slot                               <= v_np;
                                    v_np                                    := v_np + 1;
                                else
                                    state                                   <= FINISH;
                                end if;
                            end if;
                            kc                                              <= v_kc;
                            np                                              <= v_np;
                        end if;
                    when FINISH =>
                        if (wr_a = '0' AND rot_ofs = 0) then
                            doneflag                                        <= '1';
                        end if;
                end case;
            end if;
        end if;
    end process;

    done <= doneflag;

end Behavioral;