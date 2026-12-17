library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pSquare_hash is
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
end pSquare_hash;

architecture Behavioral of pSquare_hash is

    component SQ_dSHARE_IPM is
        Generic (bits : INTEGER := 31;
                 d : INTEGER := 2);
        Port ( clk : in STD_LOGIC;
               a : in UNSIGNED (d*bits-1 downto 0);
               c : in UNSIGNED (d*bits-1 downto 0);
               r : in UNSIGNED (d*(d-1)*bits-1 downto 0);
               b : out UNSIGNED (d*bits-1 downto 0));
    end component;
    
    component IOM is
        Generic (bits : INTEGER := 31;
                 n : INTEGER := 8);
        Port ( state_inpt : in UNSIGNED (n*bits-1 downto 0);
               state_outpt : out UNSIGNED (n*bits-1 downto 0));
    end component;
    
    component AddModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;
    
    component MulModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : out UNSIGNED (bits-1 downto 0));
    end component;
    
    component MulAddModMersenne is
        Generic ( bits : INTEGER := 31);
        Port ( a : in UNSIGNED (bits-1 downto 0);
               b : in UNSIGNED (bits-1 downto 0);
               c : in UNSIGNED (bits-1 downto 0);
               d : out UNSIGNED (bits-1 downto 0));
    end component;
    
    component FF is
        Generic ( bits : INTEGER := 31);
        Port ( clk : in STD_LOGIC;
               inpt : in UNSIGNED ((bits-1) downto 0);
               outpt : out UNSIGNED ((bits-1) downto 0));
    end component;
    
    signal iom_inpt, perm_iom, round_inpt, round_reg, round_reg2, round_reg_rev, round_rot, round_outpt : UNSIGNED (d*n*bits-1 downto 0);
    signal round_tweak, round_tweak_ts, round_tweak_tm, round_tweak_sum, round_tweak_inpt : UNSIGNED (tau*bits-1 downto 0);
    signal tweaked_round_inpt, tweaked_round_inpt0, tweaked_round_inpt1 : UNSIGNED (n*bits-1 downto 0);
    signal tweak_rc, tweak_rc_add : UNSIGNED (bits-1 downto 0);
    signal round_flayout : UNSIGNED (d*(n/2)*bits-1 downto 0);
    signal flayout_tadd, flayout_radd : UNSIGNED (d*((n-4)/2)*bits-1 downto 0);
    signal rot_pi : UNSIGNED (383 downto 0);
    constant pi : UNSIGNED (383 downto 0) := x"EF9519B3CD3A431B514A08798E3404DD020BBEA63B139B2229024E088A67CC74C4C6628B80DC1CD1C90FDAA22168C234";
    constant rm : UNSIGNED (bits-2 downto 0) := (others => '1');
    constant r : UNSIGNED (bits-1 downto 0) := ('0' & rm);
    constant tau_s : INTEGER := (tau+n-1)/n;
    constant rounds : INTEGER := 52-2*tau_s*tau_s+10*tau_s;
    constant cycles : INTEGER := rounds*n;
    signal rcs, rcs_scaled : UNSIGNED (bits-1 downto 0);
    signal sq_in, sq_ou, sq1_in, sq1_ra, sq1_ra_reg, sq1_ra_reg2, sq1_td, sq2_in, sq2_in_reg, sq2_in_reg2, sq2_ra, sq2_td : UNSIGNED (d*bits-1 downto 0);
    signal t1, t2 : UNSIGNED (d*bits-1 downto 0);
    signal rst_reg, tweak_active, tweak_select, sq_select, linear_active, doneflag : STD_LOGIC;
    
begin

    -- Round-Tweak Update and Addition
    TWK0: if tau /= 0 generate
        round_tweak_sum(bits-1 downto 0) <= round_tweak_ts(bits-1 downto 0);
        ADD1: AddModMersenne Generic Map (bits) Port Map (tweak_rc, round_tweak_sum(tau*bits-1 downto (tau-1)*bits), tweak_rc_add);
        ADD2: AddModMersenne Generic Map (bits) Port Map (tweak_rc_add, round_tweak_ts(tau*bits-1 downto (tau-1)*bits), round_tweak_tm(tau*bits-1 downto (tau-1)*bits));
        SUM: for i in 1 to tau-1 generate
            ADD3: AddModMersenne Generic Map (bits) Port Map (round_tweak_ts((i+1)*bits-1 downto i*bits), round_tweak_sum(i*bits-1 downto (i-1)*bits), round_tweak_sum((i+1)*bits-1 downto i*bits));
            ADD4: AddModMersenne Generic Map (bits) Port Map (round_tweak_ts(i*bits-1 downto (i-1)*bits), round_tweak_sum(tau*bits-1 downto (tau-1)*bits), round_tweak_tm(i*bits-1 downto (i-1)*bits));
        end generate;
        TS: for i in 0 to tau-1 generate
            round_tweak_ts((i+1)*bits-1 downto i*bits) <= round_tweak((i+1)*bits-1 downto i*bits) XOR ('0' & round_tweak((i+1)*bits-1 downto i*bits+1)) XOR r;
        end generate;
    end generate;
    TWK1: if tau_s = 1 generate
        RTI1: for i in 0 to tau-1 generate
            ADD5: MulAddModMersenne Generic Map (bits) Port Map (round_tweak_inpt((tau-i)*bits-1 downto (tau-1-i)*bits), coef0_inverse, round_inpt((i+1)*bits-1 downto i*bits), tweaked_round_inpt((i+1)*bits-1 downto i*bits));
        end generate;
    end generate;
    TWK2: if tau_s = 2 generate
        RTI2: for i in 0 to n-1 generate
            ADD6: MulAddModMersenne Generic Map (bits) Port Map (round_tweak_inpt((tau-i)*bits-1 downto (tau-1-i)*bits), coef0_inverse, round_inpt((i+1)*bits-1 downto i*bits), tweaked_round_inpt0((i+1)*bits-1 downto i*bits));
            tweaked_round_inpt((i+1)*bits-1 downto i*bits) <= tweaked_round_inpt0((i+1)*bits-1 downto i*bits) when tweak_select = '0' else tweaked_round_inpt1((i+1)*bits-1 downto i*bits);
        end generate;
        RTI3: for i in n to tau-1 generate
            ADD7: MulAddModMersenne Generic Map (bits) Port Map (round_tweak_inpt((tau-i)*bits-1 downto (tau-1-i)*bits), coef0_inverse, round_inpt((i-n+1)*bits-1 downto (i-n)*bits), tweaked_round_inpt1((i-n+1)*bits-1 downto (i-n)*bits));
        end generate;
        RTI4: for i in tau to 2*n-1 generate
            tweaked_round_inpt1((i-n+1)*bits-1 downto (i-n)*bits) <= round_inpt((i-n+1)*bits-1 downto (i-n)*bits);
        end generate;
    end generate;
    NTWK: for i in tau to n-1 generate
        tweaked_round_inpt((i+1)*bits-1 downto i*bits) <= round_inpt((i+1)*bits-1 downto i*bits);
    end generate;
    round_tweak_inpt <= round_tweak when tweak_active = '1' else (others => '0');
    
    -- Input/Output Matrix and Word Reordering
    iom_inpt <= perm_inpt when rst = '1' else round_reg_rev;
    IO_Matrix: for i in 0 to d-1 generate
        IO_Matrix_s: IOM Generic Map (bits, n) Port Map (iom_inpt((i+1)*n*bits-1 downto i*n*bits), perm_iom((i+1)*n*bits-1 downto i*n*bits));
        IO_Reverse: for j in 0 to n-1 generate
            round_reg_rev((i*n+n-j)*bits-1 downto (i*n+n-1-j)*bits) <= round_reg((i*n+j+1)*bits-1 downto (i*n+j)*bits);
            perm_outpt((i*n+n-j)*bits-1 downto (i*n+n-1-j)*bits) <= perm_iom((i*n+j+1)*bits-1 downto (i*n+j)*bits);
        end generate;
    end generate;
    
    -- Non-Linear Layer
    -- Round-Constant Partitioning and Addition
    rcs <= rot_pi((n/4-1)*64+bits-1 downto (n/4-1)*64) when sq_select = '0' else rot_pi((n/4-1)*64+32+bits-1 downto (n/4-1)*64+32);
    MUL1: MulModMersenne Generic Map (bits) Port Map (rcs, coef0_inverse, rcs_scaled);
    ADD8: AddModMersenne Generic Map (bits) Port Map (tweaked_round_inpt(2*bits-1 downto bits), rcs_scaled, sq1_in(bits-1 downto 0));
    ADD9: AddModMersenne Generic Map (bits) Port Map (sq1_td(bits-1 downto 0), rcs_scaled, sq2_in(bits-1 downto 0));
    -- F Function
    FF1: FF Generic Map (bits) Port Map (clk, sq2_in(bits-1 downto 0), sq2_in_reg(bits-1 downto 0));
    sq_in <= sq1_in when sq_select = '0' else sq2_in;
    SQU: SQ_dSHARE_IPM Generic Map (bits, d) Port Map (clk, sq_in, coefficients, fresh_randomness, sq_ou);
    ADD10: AddModMersenne Generic Map (bits) Port Map (sq1_ra(bits-1 downto 0), round_reg2(2*bits-1 downto bits), sq1_td(bits-1 downto 0));
    NLL: for j in 0 to d-1 generate
        ADD11: AddModMersenne Generic Map (bits) Port Map (round_reg2((j*n+1)*bits-1 downto (j*n)*bits), sq_ou((j+1)*bits-1 downto j*bits), sq1_ra((j+1)*bits-1 downto j*bits));
        ADD12: AddModMersenne Generic Map (bits) Port Map (sq1_ra_reg2((j+1)*bits-1 downto j*bits), sq_ou((j+1)*bits-1 downto j*bits), sq2_ra((j+1)*bits-1 downto j*bits));
        ADD13: AddModMersenne Generic Map (bits) Port Map (sq2_ra((j+1)*bits-1 downto j*bits), sq2_in_reg2((j+1)*bits-1 downto j*bits), sq2_td((j+1)*bits-1 downto j*bits));
        ADD14: AddModMersenne Generic Map (bits) Port Map (round_reg2(((j+1)*n-1)*bits-1 downto ((j+1)*n-2)*bits), sq2_ra((j+1)*bits-1 downto j*bits), round_flayout((j*(n/2)+1)*bits-1 downto (j*(n/2))*bits));
        ADD15: AddModMersenne Generic Map (bits) Port Map (round_reg2((j+1)*n*bits-1 downto ((j+1)*n-1)*bits), sq2_td((j+1)*bits-1 downto j*bits), round_flayout((j*(n/2)+2)*bits-1 downto (j*(n/2)+1)*bits));
        FF2: FF Generic Map (bits) Port Map (clk, sq1_ra((j+1)*bits-1 downto j*bits), sq1_ra_reg((j+1)*bits-1 downto j*bits));
        FF3: FF Generic Map (bits) Port Map (clk, sq1_ra_reg((j+1)*bits-1 downto j*bits), sq1_ra_reg2((j+1)*bits-1 downto j*bits));
        FF4: FF Generic Map (bits) Port Map (clk, sq2_in_reg((j+1)*bits-1 downto j*bits), sq2_in_reg2((j+1)*bits-1 downto j*bits));
        round_flayout((j+1)*(n/2)*bits-1 downto (j*(n/2)+2)*bits) <= round_reg2(((j+1)*n-2)*bits-1 downto (j*n+n/2)*bits);
        round_rot((j*n+n/2-2)*bits-1 downto j*n*bits) <= round_reg2((j*n+n/2)*bits-1 downto (j*n+2)*bits);
        round_rot((j*n+n/2)*bits-1 downto (j*n+n/2-2)*bits) <= round_reg2((j*n+2)*bits-1 downto j*n*bits);
        round_rot((j+1)*n*bits-1 downto (j*n+n/2)*bits) <= round_flayout((j+1)*(n/2)*bits-1 downto j*(n/2)*bits);
        IF1: if j > 0 generate
            ADD16: AddModMersenne Generic Map (bits) Port Map (sq1_ra((j+1)*bits-1 downto j*bits), round_reg2((j*n+2)*bits-1 downto (j*n+1)*bits), sq1_td((j+1)*bits-1 downto j*bits));
            FF5: FF Generic Map (bits) Port Map (clk, sq1_td((j+1)*bits-1 downto j*bits), sq2_in_reg((j+1)*bits-1 downto j*bits));
            sq1_in((j+1)*bits-1 downto j*bits) <= round_inpt((j*n+2)*bits-1 downto (j*n+1)*bits);
            sq2_in((j+1)*bits-1 downto j*bits) <= sq1_td((j+1)*bits-1 downto j*bits);
        end generate;
    end generate;
    
    -- Linear Layer
    LLL: for i in 0 to d-1 generate
        ADD17: AddModMersenne Generic Map (bits) Port Map (round_rot((((i*2+1)*n)/2-1)*bits-1 downto (((i*2+1)*n)/2-2)*bits), round_rot((((i*2+1)*n)/2)*bits-1 downto (((i*2+1)*n)/2-1)*bits), t1((i+1)*bits-1 downto i*bits));
        ADD18: AddModMersenne Generic Map (bits) Port Map (round_rot((((i*2+1)*n)/2-1)*bits-1 downto (((i*2+1)*n)/2-2)*bits), t1((i+1)*bits-1 downto i*bits), t2((i+1)*bits-1 downto i*bits));
        TADD : for j in 0 to ((n/4)-2) generate
            ADD19: AddModMersenne Generic Map (bits) Port Map (round_flayout(((i+1)*(n/2)-1-2*j)*bits-1 downto ((i+1)*(n/2)-2-2*j)*bits), t2((i+1)*bits-1 downto i*bits), flayout_tadd(((i+1)*((n-4)/2)-1-2*j)*bits-1 downto ((i+1)*((n-4)/2)-2-2*j)*bits));
            ADD20: AddModMersenne Generic Map (bits) Port Map (round_flayout(((i+1)*(n/2)-2*j)*bits-1 downto ((i+1)*(n/2)-1-2*j)*bits), t1((i+1)*bits-1 downto i*bits), flayout_tadd(((i+1)*((n-4)/2)-2*j)*bits-1 downto ((i+1)*((n-4)/2)-1-2*j)*bits));
            RADD: if j > 0 generate
                ADD21: AddModMersenne Generic Map (bits) Port Map (round_rot((((i*2+1)*n)/2-1-2*j)*bits-1 downto (((i*2+1)*n)/2-2-2*j)*bits), flayout_radd(((i*(n-4))/2+2*j-1)*bits-1 downto ((i*(n-4))/2+2*j-2)*bits), flayout_radd(((i*(n-4))/2+2*j+1)*bits-1 downto ((i*(n-4))/2+2*j)*bits));
                ADD22: AddModMersenne Generic Map (bits) Port Map (round_rot((((i*2+1)*n)/2-2*j)*bits-1 downto (((i*2+1)*n)/2-1-2*j)*bits), flayout_radd(((i*(n-4))/2+2*j)*bits-1 downto ((i*(n-4))/2+2*j-1)*bits), flayout_radd(((i*(n-4))/2+2*j+2)*bits-1 downto ((i*(n-4))/2+2*j+1)*bits));
            end generate;
        end generate;
        flayout_radd(((i*(n-4))/2+2)*bits-1 downto ((i*(n-4))/2)*bits) <= flayout_tadd((i+1)*((n-4)/2)*bits-1 downto ((i+1)*((n-4)/2)-2)*bits);        
        round_outpt((i*n+2)*bits-1 downto i*n*bits) <= round_flayout(((i*n)/2+2)*bits-1 downto ((i*n)/2)*bits);
        round_outpt((((i*2+1)*n)/2-2)*bits-1 downto (i*n+2)*bits) <= flayout_tadd(((i+1)*((n-4)/2)-2)*bits-1 downto ((i*(n-4))/2)*bits);
        round_outpt((((i*2+1)*n)/2)*bits-1 downto (((i*2+1)*n)/2-2)*bits) <= flayout_radd((i+1)*((n-4)/2)*bits-1 downto ((i+1)*((n-4)/2)-2)*bits);
        round_outpt((i+1)*n*bits-1 downto (((i*2+1)*n)/2)*bits) <= round_rot((((i*2+1)*n)/2)*bits-1 downto i*n*bits);
    end generate;
    
    -- Round Input Mux
    round_inpt <= (others => '0') when (doneflag = '1') else round_reg2 when (rst_reg = '1' OR sq_select = '1') else round_outpt when (linear_active = '1') else round_rot;
    
    -- State Machine
    FSM: process(clk)
        variable cyclecounter : INTEGER range 0 to cycles;
    begin
        if rising_edge(clk) then
            if (rst = '1') then
                if (read_inpt = '1') then
                    round_reg                                   <= round_inpt(d*n*bits-1 downto n*bits) & tweaked_round_inpt;
                    round_reg2                                  <= perm_iom;
                else
                    round_reg                                   <= (others => '0');
                    round_reg2                                  <= (others => '0');
                end if;
                tweak_rc                                        <= (2 downto 0 => '1', others => '0');
                round_tweak                                     <= tweak_inpt;
                rot_pi                                          <= pi;
                cyclecounter                                    := 0;
                tweak_active                                    <= '1';
                tweak_select                                    <= '0';
                sq_select                                       <= '0';
                linear_active                                   <= '0';
                doneflag                                        <= '0';
            else
                if(doneflag = '0') then
                    round_reg                                   <= round_inpt(d*n*bits-1 downto n*bits) & tweaked_round_inpt;
                    round_reg2                                  <= round_reg;
                    if (cyclecounter < cycles) then
                        cyclecounter                            := cyclecounter + 1;
                    else
                        doneflag                                <= '1';
                    end if;
                    if ((cyclecounter mod (4*n)) = 0 OR (cyclecounter mod (4*n)) = (4*n-1)) then
                        if ((cyclecounter mod (4*n)) = (4*n-1)) then
                            if (tau_s = 1) OR (tweak_select = '1') then
                                tweak_rc                        <= tweak_rc(bits-2 downto 0) & '1';
                                round_tweak                     <= round_tweak_tm;
                            end if;
                            tweak_select                        <= tweak_select XOR '1';
                        end if;
                        tweak_active                            <= '1';
                    else
                        tweak_active                            <= '0';
                    end if;
                    if ((cyclecounter mod n) = 0 OR (cyclecounter mod n) = (n-1)) then
                        linear_active                           <= '1';
                    else
                        linear_active                           <= '0';
                    end if;
                    if ((cyclecounter mod 2) = 1) then
                        sq_select                               <= sq_select XOR '1';
                        if (sq_select = '1') then
                            rot_pi(63 downto 0)                 <= rot_pi((n/4-1)*64+62 downto (n/4-1)*64) & rot_pi((n/4-1)*64+63);
                            for i in 1 to (n/4-1) loop
                                rot_pi((i+1)*64-1 downto i*64)  <= rot_pi(i*64-1 downto (i-1)*64);
                            end loop;
                        end if;
                    end if;
                end if;
            end if;
            rst_reg                                             <= rst;
        end if;
    end process;

    done <= doneflag;
    
end Behavioral;