`default_nettype none

module chip_top #(
    // Power/ground pads for I/O
    parameter NUM_DVDD_PADS = 6,
    parameter NUM_DVSS_PADS = 8,

    // Power/ground pads for core
    parameter NUM_VDD_PADS = 2,
    parameter NUM_VSS_PADS = 2
    )(
    `ifdef USE_POWER_PINS
    inout  wire VDD,
    inout  wire VSS,
    inout  wire DVDD,
    inout  wire DVSS,
    `endif

    inout  wire clk_PAD,
    inout  wire rst_PAD,
    inout  wire read_PAD,
    inout  wire write_PAD,
    inout  wire [2:0] address_PAD,
    inout  wire [15:0] data_in_PAD,
    inout  wire [30:0] data_out_PAD,
    inout  wire trigger_PAD,
    inout  wire analog_PAD
);

    wire clk_PAD2CORE;
    wire rst_PAD2CORE;
    wire read_PAD2CORE;
    wire write_PAD2CORE;
    wire [2:0] address_PAD2CORE;
    wire [15:0] data_in_PAD2CORE;
    wire [30:0] data_out_CORE2PAD;
    wire trigger_CORE2PAD;

    // In the foundry pads, the I/O and
    // core voltage domains are shorted
    `ifdef USE_POWER_PINS
    assign VDD = DVDD;
    assign VSS = DVSS;
    `endif

    // Power/ground pad instances
    generate
    for (genvar i=0; i<NUM_DVDD_PADS; i++) begin : dvdd_pads
        (* keep *)
        gf180mcu_fd_io__dvdd pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS)
            `endif
        );
    end
    for (genvar i=0; i<NUM_DVSS_PADS; i++) begin : dvss_pads
        (* keep *)
        gf180mcu_fd_io__dvss pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS)
            `endif
        );
    end
    for (genvar i=0; i<NUM_VDD_PADS; i++) begin : vdd_pads
        (* keep *)
        gf180mcu_fd_io__dvdd pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS)
            `endif
        );
    end
    for (genvar i=0; i<NUM_VSS_PADS; i++) begin : vss_pads
        (* keep *)
        gf180mcu_fd_io__dvss pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS)
            `endif
        );
    end
    endgenerate

    // Signal IO pad instances

    // Schmitt trigger for clock pad
    (* keep *)
    gf180mcu_fd_io__in_s clk_pad (
        `ifdef USE_POWER_PINS
        .DVDD   (DVDD),
        .DVSS   (DVSS),
        .VDD    (VDD),
        .VSS    (VSS),
        `endif

        .Y      (clk_PAD2CORE),
        .PAD    (clk_PAD),

        .PU     (1'b0),
        .PD     (1'b0)
    );

    // Normal inputs
    (* keep *)
    gf180mcu_fd_io__in_c rst_pad (
        `ifdef USE_POWER_PINS
        .DVDD   (DVDD),
        .DVSS   (DVSS),
        .VDD    (VDD),
        .VSS    (VSS),
        `endif

        .Y      (rst_PAD2CORE),
        .PAD    (rst_PAD),

        .PU     (1'b0),
        .PD     (1'b0)
    );

    (* keep *)
    gf180mcu_fd_io__in_c read_pad (
        `ifdef USE_POWER_PINS
        .DVDD   (DVDD),
        .DVSS   (DVSS),
        .VDD    (VDD),
        .VSS    (VSS),
        `endif

        .Y      (read_PAD2CORE),
        .PAD    (read_PAD),

        .PU     (1'b0),
        .PD     (1'b0)
    );

    (* keep *)
    gf180mcu_fd_io__in_c write_pad (
        `ifdef USE_POWER_PINS
        .DVDD   (DVDD),
        .DVSS   (DVSS),
        .VDD    (VDD),
        .VSS    (VSS),
        `endif

        .Y      (write_PAD2CORE),
        .PAD    (write_PAD),

        .PU     (1'b0),
        .PD     (1'b0)
    );

    generate
    for (genvar i=0; i<3; i++) begin : address
        (* keep *)
        gf180mcu_fd_io__in_c pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS),
            `endif

            .Y      (address_PAD2CORE[i]),
            .PAD    (address_PAD[i]),

            .PU     (1'b0),
            .PD     (1'b0)
        );
    end
    endgenerate

    generate
    for (genvar i=0; i<16; i++) begin : data_in
        (* keep *)
        gf180mcu_fd_io__in_c pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS),
            `endif

            .Y      (data_in_PAD2CORE[i]),
            .PAD    (data_in_PAD[i]),

            .PU     (1'b0),
            .PD     (1'b0)
        );
    end
    endgenerate

    // Normal outputs using bidirectional IO cells
    generate
    for (genvar i=0; i<31; i++) begin : data_out
        (* keep *)
        gf180mcu_fd_io__bi_24t pad (
            `ifdef USE_POWER_PINS
            .DVDD   (DVDD),
            .DVSS   (DVSS),
            .VDD    (VDD),
            .VSS    (VSS),
            `endif

            .A      (data_out_CORE2PAD[i]),
            .OE     (1'b1),
            .Y      (),
            .PAD    (data_out_PAD[i]),

            .CS     (1'b0),
            .SL     (1'b0),
            .IE     (1'b0),

            .PU     (1'b0),
            .PD     (1'b0)
        );
    end
    endgenerate

    (* keep *)
    gf180mcu_fd_io__bi_24t trigger_pad (
        `ifdef USE_POWER_PINS
        .DVDD   (DVDD),
        .DVSS   (DVSS),
        .VDD    (VDD),
        .VSS    (VSS),
        `endif

        .A      (trigger_CORE2PAD),
        .OE     (1'b1),
        .Y      (),
        .PAD    (trigger_PAD),

        .CS     (1'b0),
        .SL     (1'b0),
        .IE     (1'b0),

        .PU     (1'b0),
        .PD     (1'b0)
    );

    // Unused analog pad
    (* keep *)
    gf180mcu_fd_io__asig_5p0 analog_pad (
        `ifdef USE_POWER_PINS
        .DVDD   (DVDD),
        .DVSS   (DVSS),
        .VDD    (VDD),
        .VSS    (VSS),
        `endif
        .ASIG5V (analog_PAD)
    );

    // Core design
    Cloneless toplevel (
       `ifdef USE_POWER_PINS
        .VSS            (VSS),
        .VDD            (VDD),
        `endif
        .clk            (clk_PAD2CORE),
        .rst            (rst_PAD2CORE),
        .read           (read_PAD2CORE),
        .write          (write_PAD2CORE),
        .address        (address_PAD2CORE),
        .data_in        (data_in_PAD2CORE),
        .data_out       (data_out_CORE2PAD),
        .trigger        (trigger_CORE2PAD)
    );

    // Do not remove, necessary for tapeout
    (* keep *) gf180mcu_ws_ip__qrcode_id qrcode_id ();
    (* keep *) gf180mcu_ws_ip__shuttle_id shuttle_id ();
    (* keep *) gf180mcu_ws_ip__project_id project_id ();
    (* keep *) gf180mcu_ws_ip__marker marker ();

    // wafer.space logo - can be removed if desired
    (* keep *) gf180mcu_ws_ip__logo wafer_space_logo ();

endmodule

`default_nettype wire
