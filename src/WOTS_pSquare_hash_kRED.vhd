library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity WOTS_pSquare_hash_kRED is
    Generic (bits : INTEGER := 31;
             n : INTEGER := 8;
             d : INTEGER := 2;
             k : INTEGER := 2);
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           coeffs : in STD_LOGIC_VECTOR (k*d*bits-1 downto 0);
           inv_coeffs : in STD_LOGIC_VECTOR (k*d*bits-1 downto 0);
           msg : in STD_LOGIC_VECTOR ((bits*n)/2-1 downto 0);
           sk : in STD_LOGIC_VECTOR ((bits*n*d)/2-1 downto 0);
           trv_keys : in STD_LOGIC_VECTOR (k*80-1 downto 0);
           trv_ivs : in STD_LOGIC_VECTOR (k*80-1 downto 0);
           sig : out STD_LOGIC_VECTOR (((bits*n)/8)*((bits*n)/2)-1 downto 0);
           done : out STD_LOGIC);
end WOTS_pSquare_hash_kRED;

architecture Behavioral of WOTS_pSquare_hash_kRED is

    component WOTS_pSquare_hash is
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
               sig_shift : in STD_LOGIC;
               sig : out UNSIGNED (((n*bits)/8)*((d*n*bits)/2)-1 downto 0);
               done : out STD_LOGIC);
    end component;

    component Trivium is
        Generic (output_bits : INTEGER := 64);
        Port (  clk : in STD_LOGIC;
                rst : in STD_LOGIC;
                en : in STD_LOGIC;
                key : in STD_LOGIC_VECTOR (79 downto 0);
                iv : in STD_LOGIC_VECTOR (79 downto 0);
                stream_out : out STD_LOGIC_VECTOR (output_bits-1 downto 0));
    end component;

    component FSM_k_WOTS is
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
    end component;

    component MulModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;

    constant keybits : INTEGER := (bits*n*d)/2;
    constant chains : INTEGER := (bits*n)/8;

    signal wots_sks : UNSIGNED (k*keybits-1 downto 0);
    signal wots_sigs : UNSIGNED (k*chains*keybits-1 downto 0);
    signal wots_slots : UNSIGNED (k*keybits-1 downto 0);
    signal wots_rsts, wots_read_inpts, wots_sig_shifts, wots_dones : STD_LOGIC_VECTOR (k-1 downto 0);
    signal trv_outs : STD_LOGIC_VECTOR (k*d*(d-1)*bits-1 downto 0);
    signal trv_rsts, trv_ens : STD_LOGIC_VECTOR (k-1 downto 0);

    signal fsm_words : UNSIGNED (k*bits-1 downto 0);
    signal fsm_words_comp : STD_LOGIC_VECTOR (k-2 downto 0);
    signal fsm_valids, fsm_oks, fsm_dones : STD_LOGIC_VECTOR (k-1 downto 0);

    signal coicos : UNSIGNED (k*d*bits-1 downto 0);

    signal sig_reg : UNSIGNED (((bits*n)/8)*((bits*n)/2)-1 downto 0);
    signal det_ok, done_reg : STD_LOGIC;

begin

    RED: for i in 0 to k-1 generate
        WOTSs: WOTS_pSquare_hash Generic Map (bits, n, d) Port Map (clk, wots_rsts(i), wots_read_inpts(i), UNSIGNED(coeffs((i+1)*d*bits-1 downto i*d*bits)), UNSIGNED(inv_coeffs((i*d+1)*bits-1 downto i*d*bits)), UNSIGNED(msg), wots_sks((i+1)*keybits-1 downto i*keybits), UNSIGNED(trv_outs((i+1)*d*(d-1)*bits-1 downto i*d*(d-1)*bits)), wots_sig_shifts(i), wots_sigs((i+1)*chains*keybits-1 downto i*chains*keybits), wots_dones(i));
        TRVs: Trivium Generic Map (d*(d-1)*bits) Port Map (clk, trv_rsts(i), trv_ens(i), trv_keys((i+1)*80-1 downto i*80), trv_ivs((i+1)*80-1 downto i*80), trv_outs((i+1)*d*(d-1)*bits-1 downto i*d*(d-1)*bits));
        FSMs: FSM_k_WOTS Generic Map (bits, n, d, k, i) Port Map (clk, rst, UNSIGNED(coeffs), coicos((i+1)*d*bits-1 downto i*d*bits), sk, wots_slots, wots_dones, wots_rsts(i), wots_read_inpts(i), wots_sks((i+1)*keybits-1 downto i*keybits), wots_sig_shifts(i), trv_rsts(i), trv_ens(i), fsm_words((i+1)*bits-1 downto i*bits), fsm_valids(i), fsm_oks(i), fsm_dones(i));
        SLOTs: for j in 0 to d-1 generate
            wots_slots(i*keybits+(j+1)*((n*bits)/2)-1 downto i*keybits+j*((n*bits)/2)) <= wots_sigs(i*chains*keybits+(j*chains+1)*((n*bits)/2)-1 downto i*chains*keybits+j*chains*((n*bits)/2));
        end generate;
    end generate;

    COICOk: for i in 0 to k-1 generate
        COICOd: for j in 0 to d-1 generate
            Mul: MulModMersenne Generic Map (bits) Port Map (UNSIGNED(coeffs((j+1)*bits-1 downto j*bits)), UNSIGNED(inv_coeffs((i*d+j+1)*bits-1 downto (i*d+j)*bits)), coicos((i*d+j+1)*bits-1 downto (i*d+j)*bits));
        end generate;
    end generate;

    CMP: for i in 1 to k-1 generate
        fsm_words_comp(i-1) <= '1' when (fsm_words(bits-1 downto 0) = fsm_words((i+1)*bits-1 downto i*bits)) else '0';
    end generate;

    DET: process(clk)
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                det_ok                  <= '1';
                done_reg                <= '0';
            else
                if (fsm_valids /= (k-1 downto 0 => '0')) then
                    if (fsm_valids = (k-1 downto 0 => '1') AND fsm_words_comp = (k-2 downto 0 => '1')) then
                        sig_reg         <= fsm_words(bits-1 downto 0) & sig_reg(((bits*n)/8)*((bits*n)/2)-1 downto bits);
                    else
                        det_ok          <= '0';
                    end if;
                end if;
                if (fsm_dones = (k-1 downto 0 => '1')) then
                    if (det_ok = '1' AND (fsm_oks = (k-1 downto 0 => '1') OR fsm_oks = (k-1 downto 0 => '0'))) then
                        done_reg        <= '1';
                    end if;
                end if;
            end if;
        end if;
    end process;

    sig <= STD_LOGIC_VECTOR(sig_reg);
    done <= done_reg;

end Behavioral;
