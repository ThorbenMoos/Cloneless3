library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity FSM_k_WOTS is
    Generic (bits : INTEGER := 31;
             n : INTEGER := 8;
             d : INTEGER := 2;
             k : INTEGER := 2;
             r : INTEGER := 0);
    Port (  clk : in STD_LOGIC;
            rst : in STD_LOGIC;
            coeffs : in UNSIGNED (k*d*bits-1 downto 0);
            coicos : in UNSIGNED (d*bits-1 downto 0);
            sk : in STD_LOGIC_VECTOR ((bits*n*d)/2-1 downto 0);
            wots_slots : in UNSIGNED (k*((bits*n*d)/2)-1 downto 0);
            wots_dones : in STD_LOGIC_VECTOR (k-1 downto 0);
            wots_rst : out STD_LOGIC;
            wots_read_inpt : out STD_LOGIC;
            wots_sk : out UNSIGNED ((bits*n*d)/2-1 downto 0);
            wots_sig_shift : out STD_LOGIC;
            trv_rst : out STD_LOGIC;
            trv_en : out STD_LOGIC;
            sig_word : out UNSIGNED (bits-1 downto 0);
            sig_valid : out STD_LOGIC;
            ok : out STD_LOGIC;
            done : out STD_LOGIC);
end FSM_k_WOTS;

architecture Behavioral of FSM_k_WOTS is

    component MulAddModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : in UNSIGNED (bits-1 downto 0);
               d : out UNSIGNED (bits-1 downto 0));
    end component;

    component MulModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;

    function maximum (a, b : INTEGER) return INTEGER is
    begin
        if (a > b) then
            return a;
        end if;
        return b;
    end function;

    constant hw : INTEGER := n/2;
    constant keybits : INTEGER := (bits*n*d)/2;
    constant chains : INTEGER := (bits*n)/8;
    constant rng_cycles : INTEGER := (1152+d*(d-1)*bits-1)/(d*(d-1)*bits);
    constant prep_cycles : INTEGER := maximum(rng_cycles, hw);

    signal cap_words, y : UNSIGNED (k*d*bits-1 downto 0);
    signal acc, u0, mac_a, mac_b, mac_c, mac_out, mac_norm : UNSIGNED (bits-1 downto 0);
    signal cnt : INTEGER range 0 to prep_cycles-1;
    signal s_c : INTEGER range 0 to chains-1;
    signal w_c : INTEGER range 0 to hw-1;
    signal t_c : INTEGER range 0 to k*d;
    signal r_c : INTEGER range 0 to k-1;
    signal j_c : INTEGER range 0 to d-1;
    signal m_c : INTEGER range 0 to k*d-1;
    signal pass, ok_reg : STD_LOGIC;

    type states is (S_RNG, S_LOAD, S_RUN, S_READ, S_IDLE);
    signal state : states;

begin

    -- Adapt key sharing to coefficients of own redundancy domain
    CONV: if r > 0 generate
        signal conv_in, conv_out : UNSIGNED (d*bits-1 downto 0);
        signal staging : UNSIGNED (keybits-1 downto 0);
        signal conv_w : INTEGER range 0 to hw-1;
    begin
        conv_w <= cnt when (cnt < hw) else hw-1;
        CONVs: for j in 0 to d-1 generate
            signal sk_share : UNSIGNED (hw*bits-1 downto 0);
        begin
            sk_share <= UNSIGNED(sk((j+1)*hw*bits-1 downto j*hw*bits));
            conv_in((j+1)*bits-1 downto j*bits) <= sk_share((conv_w+1)*bits-1 downto conv_w*bits);
            Mul: MulModMersenne Generic Map (bits) Port Map (conv_in((j+1)*bits-1 downto j*bits), coicos((j+1)*bits-1 downto j*bits), conv_out((j+1)*bits-1 downto j*bits));
        end generate;
        STAGE: process(clk)
        begin
            if rising_edge(clk) then
                if (rst = '0' AND state = S_RNG AND cnt < hw) then
                    for j in 0 to d-1 loop
                        staging((j+1)*hw*bits-1 downto j*hw*bits) <= conv_out((j+1)*bits-1 downto j*bits) & staging((j+1)*hw*bits-1 downto (j*hw+1)*bits);
                    end loop;
                end if;
            end if;
        end process;
        wots_sk <= staging;
    end generate;
    NOCONV: if r = 0 generate
        wots_sk <= UNSIGNED(sk);
    end generate;

    -- Capture current word of all redundancy domains
    CAPk: for i in 0 to k-1 generate
        CAPs: for j in 0 to d-1 generate
            cap_words((i*d+j+1)*bits-1 downto (i*d+j)*bits) <= wots_slots(i*keybits+(j*hw+w_c+1)*bits-1 downto i*keybits+(j*hw+w_c)*bits);
        end generate;
    end generate;

    -- Unshare outputs
    m_c <= r_c*d+j_c;
    mac_a <= y((m_c+1)*bits-1 downto m_c*bits);
    mac_b <= coeffs((m_c+1)*bits-1 downto m_c*bits);
    mac_c <= acc when (j_c /= 0) else (others => '0');
    MAC: MulAddModMersenne Generic Map (bits) Port Map (mac_a, mac_b, mac_c, mac_out);
    mac_norm <= (others => '0') when (mac_out = (bits-1 downto 0 => '1')) else mac_out;

    wots_sig_shift <= '1' when (state = S_READ AND t_c = k*d AND w_c = hw-1) else '0';
    ok <= ok_reg;

    -- State Machine
    FSM: process(clk)
        variable v_ok : STD_LOGIC;
        variable v_u0 : UNSIGNED (bits-1 downto 0);
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                wots_rst                                <= '1';
                wots_read_inpt                          <= '0';
                trv_rst                                 <= '1';
                trv_en                                  <= '0';
                sig_word                                <= (others => '0');
                sig_valid                               <= '0';
                ok_reg                                  <= '1';
                done                                    <= '0';
                cnt                                     <= 0;
                state                                   <= S_RNG;
            else
                sig_valid                               <= '0';
                case state is

                    when S_RNG =>           trv_rst                                 <= '0';
                                            trv_en                                  <= '1';
                                            if (cnt = prep_cycles-1) then
                                                state                               <= S_LOAD;
                                            else
                                                cnt                                 <= cnt + 1;
                                            end if;

                    when S_LOAD =>          wots_read_inpt                          <= '1';
                                            state                                   <= S_RUN;

                    when S_RUN =>           wots_rst                                <= '0';
                                            wots_read_inpt                          <= '0';
                                            if (wots_dones = (k-1 downto 0 => '1')) then
                                                s_c                                 <= 0;
                                                w_c                                 <= 0;
                                                t_c                                 <= 0;
                                                pass                                <= '0';
                                                state                               <= S_READ;
                                            end if;

                    when S_READ =>          if (t_c = 0) then
                                                y                                   <= cap_words;
                                                r_c                                 <= 0;
                                                j_c                                 <= 0;
                                                t_c                                 <= 1;
                                            else
                                                acc                                 <= mac_out;
                                                v_ok                                := ok_reg;
                                                v_u0                                := u0;
                                                if (j_c = d-1) then
                                                    if (r_c = 0) then
                                                        v_u0                        := mac_norm;
                                                    elsif (mac_norm /= u0) then
                                                        v_ok                        := '0';
                                                    end if;
                                                    u0                              <= v_u0;
                                                    ok_reg                          <= v_ok;
                                                    j_c                             <= 0;
                                                    if (r_c = k-1) then
                                                        sig_valid                   <= '1';
                                                        if (pass = '1' AND v_ok = '1') then
                                                            sig_word                <= v_u0;
                                                        else
                                                            sig_word                <= (others => '0');
                                                        end if;
                                                        t_c                         <= 0;
                                                        if (w_c = hw-1) then
                                                            w_c                     <= 0;
                                                            if (s_c = chains-1) then
                                                                s_c                 <= 0;
                                                                if (pass = '1') then
                                                                    state           <= S_IDLE;
                                                                else
                                                                    pass            <= '1';
                                                                end if;
                                                            else
                                                                s_c                 <= s_c + 1;
                                                            end if;
                                                        else
                                                            w_c                     <= w_c + 1;
                                                        end if;
                                                    else
                                                        r_c                         <= r_c + 1;
                                                        t_c                         <= t_c + 1;
                                                    end if;
                                                else
                                                    j_c                             <= j_c + 1;
                                                    t_c                             <= t_c + 1;
                                                end if;
                                            end if;

                    when S_IDLE =>          wots_rst                                <= '1';
                                            trv_rst                                 <= '1';
                                            trv_en                                  <= '0';
                                            done                                    <= '1';

                end case;
            end if;
        end if;
    end process;

end Behavioral;
