`timescale 1ns / 1ps

module TB_chip_top_WOTS_pSquare_hash_kRED;

reg clk, rst, read, write, pkswitch;
reg [2:0] address;
reg [15:0] data_in;
reg [3843:0] signature;
reg [3:0] state = 4'b0000;

wire clk_PAD, rst_PAD, read_PAD, write_PAD, trigger_PAD, trigger, analog_PAD;
wire [2:0] address_PAD;
wire [15:0] data_in_PAD;
wire [30:0] data_out;
wire [255:0] key;
wire [159:0] seed;

parameter clk_period = 10;
integer counter;

// Unit Under Test
chip_top UUT (.clk_PAD(clk_PAD), .rst_PAD(rst_PAD), .read_PAD(read_PAD), .write_PAD(write_PAD), .address_PAD(address_PAD), .data_in_PAD(data_in_PAD), .data_out_PAD(data_out), .trigger_PAD(trigger), .analog_PAD(analog_PAD));

// Test Vector
assign key = 256'h0086C9A0908F852319BB0251103FED9A07E002D77460F6C45F6B3931FCC310A4;
assign seed = 160'hC4C1E9A9DB026CCA5B1F2835A77D200C2F1197C4;
assign clk_PAD = clk;
assign #3 rst_PAD = rst;
assign #3 read_PAD = read;
assign #3 write_PAD = write;
assign #3 address_PAD = address;
assign #3 data_in_PAD = data_in;

// Clock Process
always begin
    clk <= 0;
    #(clk_period/2);
    clk <= 1;
    #(clk_period/2);
end

// Stimulation Process
always @(posedge clk) begin
    case(state)
        4'b0000:
            begin
                rst                                     <= 1'b1;
                read                                    <= 1'b0;
                write                                   <= 1'b0;
                address                                 <= 3'b000;
                data_in                                 <= 16'h0000;
                signature                               <= 3844'h0;
                pkswitch                                <= 1'b0;
                counter                                  = 0;
                state                                    = 4'b0001;
            end
        4'b0001:
            begin
                rst                                     <= 1'b0;
                write                                   <= 1'b1;
                data_in                                 <= {14'b00000000001000, pkswitch, 1'b1};
                state                                    = 4'b0010;
            end
        4'b0010:
            begin
                address                                 <= 3'b010;
                data_in                                 <= key[240-16*counter +: 16];
                counter                                  = counter + 1;
                if (counter == 16) begin
                    counter                              = 0;
                    state                                = 4'b0011;
                end
            end
        4'b0011:
            begin
                address                                 <= 3'b011;
                data_in                                 <= seed[144-16*counter +: 16];
                counter                                  = counter + 1;
                if (counter == 10) begin
                    counter                              = 0;
                    state                                = 4'b0100;
                end
            end
        4'b0100:
            begin
                address                                 <= 3'b000;
                data_in                                 <= {14'b00000000000100, pkswitch, 1'b1};
                state                                    = 4'b0101;
            end
        4'b0101:
            begin
                read                                    <= 1'b1;
                write                                   <= 1'b0;
                address                                 <= 3'b100;
                if (data_out[30] == 1'b1) begin
                    state                                = 4'b0110;
                end
            end
        4'b0110:
            begin
                address                                 <= 3'b101;
                state                                    = 4'b0111;
            end
        4'b0111:
            begin
                signature[3813-31*counter +: 31]        <= data_out;
                counter                                  = counter + 1;
                if (counter == 124) begin
                    counter                              = 0;
                    state                                = 4'b1000;
                end
            end
        4'b1000:
            begin
                read                                    <= 1'b0;
                address                                 <= 3'b000;
                data_in                                 <= 16'h0000;
                if ((pkswitch == 1'b0 && signature == 3844'hC8665D62447874C7140B0EA5E9C7448C5EFA4964A726808E3988B44909A681F0BD4C0876C2220855673662B08958D1F5327B4756EDB2D12A6468C37C39B89B2A79922FA2DE51045762E21E978801856CBCA6942882AA6AF6AC545E28E3CFB22839495BA8A2EF3FB5EA09095488EF62A52A250D6972C97B21B16A7196A4592E161167ACFF8A8C52D8EF20D99E36B5053AA7A7CC09619C6F639E812DA1AA553BDEBA6D32606F149CD211BF287790AE68A3808A4530280A2F19422978AA4B5C3BC5A73C5B8349A0309758DCCEEFFFF76809FE33C8E9DCE17B900BE7AF16844AA963970D86AF854755BBA6FAB2A842CCC1BD5B97DCD9F24D33CAF73B4CA6C69D8D6B2020885F73A88DD6D9726A9C8A0C4AE0BD54194D51D4067E7D592CE468BEC822AFB94C2C17D4749BAA8D8CD2F29643295A813534B28CC153DD5FBAD152B10D18420AE6C4CE3960CD901801F6963FCD7F97068143F11934B21899ADC7A3C30EE1DA54D5F06A8A34980A48C566082ECAC6B27EDBC3C43398BDE804D6328DE45A4DA48EB9B232DD88EB76953FB18F652AAAA436629E17BA200FD7C0BF2C6948001EEC476BD0A4EAB5B9E8C4E3A60ACD4F006FAF967CCF0B434AF73CCFCEC3B7AA9238B2724B2F04AB3B6FBFAA3269959EE4ACB88138777C29B8530740DC85BBD1D8C) || (pkswitch == 1'b1 && signature == 3844'h8A1A3F35BE854F7838AC87A34D0ECA2C5EFA4964A726808E3988B44909A6812A7613BE50481330B608F03D5B5F19563D2AD2B6B18BE1CA1DB24EBA31B14BDC32CE63AF8151F62FC53E8570605089880DB2F8B0500FBA8A8B359303384EA6B985CC364227F29D4A82E2EDB6FCC5BA48771E052EE8BE6DF94AB3A1CF3A774A973D703E5F2A7B1FD174E18E98643A3B12D1C2BD98CABD64A96AC4BA5BD76A0372837CCBE63B3781DD56991F5C79567E0DF181C1B1EBE1E444D2A9559D87BA7C969222FEA36D9150E9AB4A3CA8C8BD931CB06BA41448C2DE58A51EBE006B775E20B7F608924EFB1612AEF365055719CBA92F6940F852CA34B59A9C376D32B4FD74E2140D7419A2B7AED791BF93B0B6F8208C984A52609E255030075EE09C1C460D3DE7874A27E124422523BF2FBC5843795667E68ED10B46D6B704D2F67EA0F420EA043D38BF3F1C10469A880A2E90BF95A5277BC4C1DE2CDC1D43C459A76425D2BD42BA2821A48FF85EF8FFBD5D07A5F9008CD8E6D464672D0A35ED7A0692318B7AF0B0F18232DD88EB76953FB18F652AAAA436627F06CE8FDD546EF7ACDAE21CA0022F91EAA1A618F8C1C5E316CA945CBED2BF6ED7EF7070B81194F68C393DF7723E4750A2B8A6F51A12CC1CB8DE8F7B9B607930A3F7505794F38D5A57A694A4FF2)) begin
                    $display("SUCCESS");
                end else begin
                    $display("FAILURE");
                end
                state                                    = 4'b1001;
            end
        4'b1001:
            begin
                rst                                     <= 1'b1;
                read                                    <= 1'b0;
                write                                   <= 1'b0;
                address                                 <= 3'b000;
                data_in                                 <= 16'h0000;
                signature                               <= 3844'h0;
                counter                                  = 0;
                if (pkswitch == 1'b0) begin
                    pkswitch                            <= 1'b1;
                    state                                = 4'b0001;
                end else begin
                    $finish;
                end
            end
    endcase
end

endmodule
