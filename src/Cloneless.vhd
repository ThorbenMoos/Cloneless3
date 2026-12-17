library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity Cloneless is
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           read : in STD_LOGIC;
           write : in STD_LOGIC;
           address : in STD_LOGIC_VECTOR (2 downto 0);
           data_in : in STD_LOGIC_VECTOR (15 downto 0);
           data_out : out STD_LOGIC_VECTOR (30 downto 0);
           trigger : out STD_LOGIC);
end Cloneless;

architecture Behavioral of Cloneless is

    component FF_srst is
        Generic ( bits : INTEGER := 4);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               inpt : in STD_LOGIC_VECTOR ((bits-1) downto 0);
               outpt : out STD_LOGIC_VECTOR ((bits-1) downto 0));
    end component;

    component FF_serpar_srst is
        Generic ( ser_bits : INTEGER := 4;
                  par_bits : INTEGER := 124);
        Port ( clk : in STD_LOGIC;
               rst : in STD_LOGIC;
               en : in STD_LOGIC;
               sel : in STD_LOGIC;
               ser_inpt : in STD_LOGIC_VECTOR ((ser_bits-1) downto 0);
               par_inpt : in STD_LOGIC_VECTOR ((par_bits-1) downto 0);
               ser_outpt : out STD_LOGIC_VECTOR ((ser_bits-1) downto 0);
               par_outpt : out STD_LOGIC_VECTOR ((par_bits-1) downto 0));
    end component;

    component WOTS_pSquare_hash_kRED is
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
    end component;

    component wots_psh_controller is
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
    end component;

    signal config_enable, key_enable, seed_enable, status_enable, data_out_enable : STD_LOGIC;
    signal config_out : STD_LOGIC_VECTOR (5 downto 0);
    signal status_in, status_out : STD_LOGIC_VECTOR (0 downto 0);
    signal data_out_out : STD_LOGIC_VECTOR (30 downto 0);
    signal data_out_ptr : INTEGER range 0 to 123;

    signal contr_en, contr_rst, ciphertext_register_parallel_enable, contr_done : STD_LOGIC;
    signal wots_psh_trng_puf_active : STD_LOGIC_VECTOR (1 downto 0);
    signal wots_psh_pk_select, trigger_active, trigger_select : STD_LOGIC;

    signal ext_key : STD_LOGIC_VECTOR (247 downto 0);
    signal seed : STD_LOGIC_VECTOR (159 downto 0);

    signal wots_psh_rst, wots_psh_done : STD_LOGIC;
    signal wots_psh_msg : STD_LOGIC_VECTOR (123 downto 0);
    signal wots_psh_sig : STD_LOGIC_VECTOR (3843 downto 0);
    signal wots_psh_trv_keys : STD_LOGIC_VECTOR (159 downto 0);
    signal wots_psh_key : STD_LOGIC_VECTOR (247 downto 0);
    constant wots_psh_msg_sign : STD_LOGIC_VECTOR (123 downto 0) := "0110111101101110011001010111011101100001011110010110001001101100011000010110001101101011011010000110111101101100011001010000";
    constant wots_psh_msg_pk : STD_LOGIC_VECTOR (123 downto 0) := (others => '1');
    constant wots_psh_const_key : STD_LOGIC_VECTOR (247 downto 0) := x"E254279BFD731B0E3E46A19B88096E7BAFBAC9A3169A987296768DDAEF1762";
    constant wots_psh_trv_ivs : STD_LOGIC_VECTOR (159 downto 0) := x"A57E40B2691F8F8BA820820AC703515E81A2B472";
    constant wots_psh_coeffs : STD_LOGIC_VECTOR (123 downto 0) := x"132F3BD45F1B1A3BFB2FB535A22919C";
    constant wots_psh_inv_coeffs : STD_LOGIC_VECTOR (123 downto 0) := x"FC388F747DE49D356D358BE5704C985";

    signal wots_psh_contr_rst, wots_psh_contr_en, wots_psh_ciphertext_register_parallel_enable, wots_psh_contr_done, wots_psh_trigger : STD_LOGIC;

begin

    -- Choose config/IO register by address
    config_enable                       <= '1' when ((address = "000") AND (write = '1')) else '0';
    key_enable                          <= '1' when ((address = "010") AND (write = '1')) else '0';
    seed_enable                         <= '1' when ((address = "011") AND (write = '1')) else '0';
    status_enable                       <= '1' when ((address = "100") AND (read = '1')) else '0';
    data_out_enable                     <= '1' when ((address = "101") AND (read = '1')) else '0';

    -- Config and IO registers
    config_r: FF_srst Generic Map (6) Port Map (clk, rst, config_enable, data_in(5 downto 0), config_out);
    key_r: FF_serpar_srst Generic Map (16, 248) Port Map (clk, rst, key_enable, '0', data_in, (others=>'0'), open, ext_key);
    seed_r: FF_serpar_srst Generic Map (16, 160) Port Map (clk, rst, seed_enable, '0', data_in, (others=>'0'), open, seed);
    status_r: FF_srst Generic Map (1) Port Map (clk, rst, status_enable, status_in, status_out);
    contr_rst                           <= config_out(5);
    contr_en                            <= config_out(4);
    wots_psh_trng_puf_active            <= config_out(3 downto 2);
    wots_psh_pk_select                  <= config_out(1);
    trigger_active                      <= config_out(0);
    status_in(0)                        <= contr_done;
    data_out                            <= status_out & (29 downto 0 => '0') when (status_enable = '1') else data_out_out when (data_out_enable = '1') else (others => '0');

    -- Signature readout
    data_out_ptr_r: process(clk)
    begin
        if rising_edge(clk) then
            if (rst = '1' OR ciphertext_register_parallel_enable = '1') then
                data_out_ptr                    <= 123;
            elsif (data_out_enable = '1') then
                if (data_out_ptr = 0) then
                    data_out_ptr                <= 123;
                else
                    data_out_ptr                <= data_out_ptr - 1;
                end if;
            end if;
        end if;
    end process;
    data_out_out                        <= wots_psh_sig(31*data_out_ptr+30 downto 31*data_out_ptr);

    -- Core <-> framework connection assignments
    wots_psh_msg                        <= wots_psh_msg_pk when (wots_psh_pk_select = '1') else wots_psh_msg_sign;
    wots_psh_contr_rst                  <= contr_rst;
    wots_psh_contr_en                   <= contr_en;
    ciphertext_register_parallel_enable <= wots_psh_ciphertext_register_parallel_enable;
    contr_done                          <= wots_psh_contr_done;
    trigger_select                      <= wots_psh_trigger;
    trigger                             <= trigger_active AND trigger_select;

    -- Inner-product masked WOTS signature based on pSquare-hash with d shares and k redundancies
    WOTS_PSH_d2_ipm_r2: WOTS_pSquare_hash_kRED Generic Map (31, 8, 2, 2) Port Map (clk, wots_psh_rst, wots_psh_coeffs, wots_psh_inv_coeffs, wots_psh_msg, wots_psh_key, wots_psh_trv_keys, wots_psh_trv_ivs, wots_psh_sig, wots_psh_done);
    WOTS_PSH_d2_ipm_r2_controller: wots_psh_controller Port Map (clk, wots_psh_contr_rst, wots_psh_contr_en, wots_psh_done, wots_psh_trng_puf_active, seed, ext_key, wots_psh_const_key, wots_psh_trv_keys, wots_psh_key, wots_psh_ciphertext_register_parallel_enable, wots_psh_rst, wots_psh_contr_done, wots_psh_trigger);

end Behavioral;
