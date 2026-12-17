MAKEFILE_DIR := $(shell dirname $(realpath $(firstword $(MAKEFILE_LIST))))

SOURCES = $(MAKEFILE_DIR)/src/*.vhd
TOPLEVEL = Cloneless
TOPTESTBENCH = TB_$(TOPLEVEL)_WOTS_pSquare_hash_kRED
IOTOPLEVEL = chip_top
IOTOPTESTBENCH = TB_$(IOTOPLEVEL)_WOTS_pSquare_hash_kRED
TESTBENCHPATH = $(MAKEFILE_DIR)/src/Testbenches
MACROPATH = $(MAKEFILE_DIR)/macros
WORKDIR = $(MAKEFILE_DIR)/work
GHDL_FLAGS = --workdir=$(WORKDIR)
GHDL_SIM_FLAGS = --stop-time=1200us --ieee-asserts=disable-at-0
PDK_ROOT ?= $(MAKEFILE_DIR)/gf180mcu
PDK ?= gf180mcuD
PDK_COMMIT ?= 354ca965b3ea7bc881dc849e27f00d1e1d7a2376
PRECHECK_ROOT = $(MAKEFILE_DIR)/gf180mcu-precheck
PRECHECK_TAG = 1.8.3
ID = G803CLON
VERILATOR ?= verilator
YOSYS ?= yosys
VERILATOR_FLAGS = --binary --timing -O3 -j 0 -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-COMBDLY
IO_MODELS = $(WORKDIR)/gf180mcu_fd_io_verilator.v
LIBERTY = $(PDK_ROOT)/$(PDK)/libs.ref/gf180mcu_fd_sc_mcu7t5v0/lib/gf180mcu_fd_sc_mcu7t5v0__tt_025C_5v00.lib
POSTLAYOUT_NETLIST = $(WORKDIR)/$(IOTOPLEVEL)_postlayout_flat.v
MACRO_MODELS = $(MACROPATH)/ringoscillator_23/runs/RUN*/final/vh/ringoscillator_23.vh $(MACROPATH)/ringoscillator_25/runs/RUN*/final/vh/ringoscillator_25.vh $(MACROPATH)/ringoscillator_47/runs/RUN*/final/vh/ringoscillator_47.vh $(MACROPATH)/tappeddelaychain/runs/RUN*/final/vh/tappeddelaychain.vh
WS_IP_MODELS = $(MACROPATH)/gf180mcu_ws_ip__logo/vh/gf180mcu_ws_ip__logo.v $(MACROPATH)/gf180mcu_ws_ip__marker/vh/gf180mcu_ws_ip__marker.v $(MACROPATH)/gf180mcu_ws_ip__project_id/vh/gf180mcu_ws_ip__project_id.v $(MACROPATH)/gf180mcu_ws_ip__qrcode_id/vh/gf180mcu_ws_ip__qrcode_id.v $(MACROPATH)/gf180mcu_ws_ip__shuttle_id/vh/gf180mcu_ws_ip__shuttle_id.v
SC = gf180mcu_fd_sc_mcu7t5v0
SYNTH_DIR = $(WORKDIR)/synth
SYNTH_NETLIST = $(MAKEFILE_DIR)/$(TOPLEVEL)_synth.v
SYNTH_FLAT_NETLIST = $(WORKDIR)/$(IOTOPLEVEL)_synth_flat.v
SYNTH_DONT_USE = $(shell sed 's/^/-dont_use /' $(PDK_ROOT)/$(PDK)/libs.tech/librelane/$(SC)/synth_exclude.cells)

all: clean analyze sim convert sim_converted clone_pdk sim_with_io cell_replacement build_macros erase_macro_rtl synthesize build_design sim_postlayout waferspace_precheck

.PHONY: all clean analyze sim convert sim_converted clone_pdk io_models sim_with_io cell_replacement build_macros erase_macro_rtl synthesize sim_synth build_design sim_postlayout waferspace_precheck

clean:
	rm -rf $(WORKDIR)
	rm -rf $(PDK_ROOT)
	rm -rf $(PRECHECK_ROOT)
	rm -rf $(MAKEFILE_DIR)/runs
	rm -rf $(MACROPATH)/*/runs
	rm -rf $(MAKEFILE_DIR)/*.v
	ghdl --clean

analyze:
	mkdir -p $(WORKDIR)
	ghdl -a $(GHDL_FLAGS) $(SOURCES)
	ghdl -a $(GHDL_FLAGS) $(TESTBENCHPATH)/$(TOPTESTBENCH).vhd
	ghdl -e $(GHDL_FLAGS) $(TOPTESTBENCH)

sim:
	ghdl -r $(GHDL_FLAGS) $(TOPTESTBENCH) $(GHDL_SIM_FLAGS)

convert:
	ghdl synth --out=verilog $(GHDL_FLAGS) $(TOPLEVEL) > $(TOPLEVEL).v

sim_converted:
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_converted --top-module $(TOPTESTBENCH)_verilog $(TESTBENCHPATH)/$(TOPTESTBENCH)_verilog.v $(TOPLEVEL).v
	$(WORKDIR)/obj_sim_converted/V$(TOPTESTBENCH)_verilog

clone_pdk:
	rm -rf $(MAKEFILE_DIR)/gf180mcu
	ciel enable $(PDK_COMMIT) --pdk-root $(PDK_ROOT) --pdk-family $(PDK) --include-libraries all

io_models:
	mkdir -p $(WORKDIR)
	sed '/rnmos/d' $(PDK_ROOT)/$(PDK)/libs.ref/gf180mcu_fd_io/verilog/gf180mcu_fd_io.v > $(IO_MODELS)

sim_with_io: io_models
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_with_io --top-module $(IOTOPTESTBENCH) $(TESTBENCHPATH)/$(IOTOPTESTBENCH).v $(IO_MODELS) $(WS_IP_MODELS) ${TOPLEVEL}.v ${IOTOPLEVEL}.sv
	$(WORKDIR)/obj_sim_with_io/V$(IOTOPTESTBENCH)

cell_replacement:
	sed -z -i 's/module inv.*i;\nendmodule\n\n//g' $(TOPLEVEL).v
	sed -z -i 's/module nand2.*a2);\nendmodule\n\n//g' $(TOPLEVEL).v
	sed -z -i 's/module buff.*inter;\nendmodule\n\n//g' $(TOPLEVEL).v
	sed -i 's/  inv /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__inv_1 /g' $(TOPLEVEL).v
	sed -i 's/  nand2 /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__nand2_1 /g' $(TOPLEVEL).v
	sed -i 's/  buff /(* keep = "true" *) gf180mcu_fd_sc_mcu7t5v0__buf_1 /g' $(TOPLEVEL).v
	sed -i 's/\.i(/\.I(/g' $(TOPLEVEL).v
	sed -i 's/\.zn(/\.ZN(/g' $(TOPLEVEL).v
	sed -i 's/\.i0(/\.I0(/g' $(TOPLEVEL).v
	sed -i 's/\.i1(/\.I1(/g' $(TOPLEVEL).v
	sed -i 's/\.s(/\.S(/g' $(TOPLEVEL).v
	sed -i 's/\.z(/\.Z(/g' $(TOPLEVEL).v
	sed -i 's/\.a1(/\.A1(/g' $(TOPLEVEL).v
	sed -i 's/\.a2(/\.A2(/g' $(TOPLEVEL).v
	sed -i 's/(input/(\n   `ifdef USE_POWER_PINS\n   inout wire VSS,\n   inout wire VDD,\n   `endif\n   input/g' $(TOPLEVEL).v
	sed -z -i 's/(\n    \./(\n    `ifdef USE_POWER_PINS\n    \.VSS(VSS),\n    \.VDD(VDD),\n    `endif\n    \./g' $(TOPLEVEL).v

build_macros:
	librelane macros/ringoscillator_23/ringoscillator_23.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk
	librelane macros/ringoscillator_25/ringoscillator_25.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk
	librelane macros/ringoscillator_47/ringoscillator_47.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk
	librelane macros/tappeddelaychain/tappeddelaychain.yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk

erase_macro_rtl:
	sed -i '/^module ringoscillator_23$$/,/^endmodule$$/d' $(TOPLEVEL).v
	sed -i '/^module ringoscillator_25$$/,/^endmodule$$/d' $(TOPLEVEL).v
	sed -i '/^module ringoscillator_47$$/,/^endmodule$$/d' $(TOPLEVEL).v
	sed -i '/^module tappeddelaychain$$/,/^endmodule$$/d' $(TOPLEVEL).v

synthesize:
	mkdir -p $(SYNTH_DIR)
	printf 'set_driving_cell $(SC)__inv_1\nset_load 72.91\n' > $(SYNTH_DIR)/abc.sdc
	printf 'strash\nscorr\ndc2\ndretime\nstrash\ndch -f\nmap\n' > $(SYNTH_DIR)/generic.abc
	printf '&get -n\n&st\n&dch\n&nf\n' > $(SYNTH_DIR)/DELAY_4.abc
	for i in 1 2 3 4 5; do printf '&st\n&syn2\n&if -g -K 6\n&synch2\n&nf\n' >> $(SYNTH_DIR)/DELAY_4.abc; done
	printf '&put\nbuffer -c -N 10\ntopo\nstime -c\nupsize -c\ndnsize -c\nstime -p\nprint_stats -m\n' >> $(SYNTH_DIR)/DELAY_4.abc
	$(YOSYS) -q -l $(SYNTH_DIR)/yosys.log -p "read_liberty -lib $(LIBERTY); read_verilog -lib $(wildcard $(MACRO_MODELS)); read_verilog $(TOPLEVEL).v; \
		hierarchy -check -top $(TOPLEVEL); chformal -remove; proc; flatten; opt_expr; opt_clean; opt -nodffe -nosdff; fsm; opt; wreduce; peepopt; opt_clean; \
		alumacc; arith_tree; share; opt; memory -nomap; opt_clean; opt -fast -full; memory_map; opt -full; techmap; opt -fast; opt -fast; \
		abc -script $(SYNTH_DIR)/generic.abc; opt -fast; opt; opt_clean -purge; \
		dfflibmap -liberty $(LIBERTY) $(SYNTH_DONT_USE); abc -constr $(SYNTH_DIR)/abc.sdc -liberty $(LIBERTY) -script $(SYNTH_DIR)/DELAY_4.abc $(SYNTH_DONT_USE); \
		opt_clean; setundef -zero; hilomap -hicell $(SC)__tieh Z -locell $(SC)__tiel ZN; splitnets; opt_clean -purge; insbuf -buf $(SC)__buf_1 I Z; \
		add -inout VSS 1 $(TOPLEVEL); add -inout VDD 1 $(TOPLEVEL); check; tee -q -o $(SYNTH_DIR)/stat.rpt stat -liberty $(LIBERTY); \
		write_verilog -noattr -noexpr -nohex -nodec -defparam $(SYNTH_NETLIST)"
	grep "Chip area" $(SYNTH_DIR)/stat.rpt

sim_synth: io_models
	$(YOSYS) -q -p "read_liberty -overwrite -ignore_miss_func $(LIBERTY); read_verilog -sv $(IOTOPLEVEL).sv; read_verilog $(SYNTH_NETLIST); hierarchy -top $(IOTOPLEVEL); flatten; opt_clean -purge; splitnets; opt_clean -purge; write_verilog -noattr $(SYNTH_FLAT_NETLIST)"
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_synth --top-module $(IOTOPTESTBENCH) $(IO_MODELS) $(WS_IP_MODELS) $(MACRO_MODELS) $(SYNTH_FLAT_NETLIST) $(TESTBENCHPATH)/$(IOTOPTESTBENCH).v
	$(WORKDIR)/obj_sim_synth/V$(IOTOPTESTBENCH)

build_design:
	librelane $(IOTOPLEVEL).yaml --pdk $(PDK) --pdk-root $(PDK_ROOT) --manual-pdk

sim_postlayout: io_models
	$(YOSYS) -q -p "read_liberty -overwrite -ignore_miss_func $(LIBERTY); read_verilog $(wildcard $(MAKEFILE_DIR)/runs/RUN*/final/nl/$(IOTOPLEVEL).nl.v); hierarchy -top $(IOTOPLEVEL); flatten; opt_clean -purge; splitnets; opt_clean -purge; write_verilog -noattr $(POSTLAYOUT_NETLIST)"
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(WORKDIR)/obj_sim_postlayout --top-module $(IOTOPTESTBENCH) $(IO_MODELS) $(WS_IP_MODELS) $(MACRO_MODELS) $(POSTLAYOUT_NETLIST) $(TESTBENCHPATH)/$(IOTOPTESTBENCH).v
	$(WORKDIR)/obj_sim_postlayout/V$(IOTOPTESTBENCH)

waferspace_precheck:
	git clone https://github.com/wafer-space/gf180mcu-precheck --branch $(PRECHECK_TAG) $(PRECHECK_ROOT)
	mkdir -p $(WORKDIR)/precheck
	PDK_ROOT=$(PDK_ROOT) PDK=$(PDK) python3 $(PRECHECK_ROOT)/precheck.py --input $(MAKEFILE_DIR)/runs/RUN*/final/gds/$(IOTOPLEVEL).gds --top $(IOTOPLEVEL) --id $(ID) --cob --dir $(WORKDIR)/precheck 