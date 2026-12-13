# SPI slave ASIC module

IVERILOG ?= iverilog
VVP      ?= vvp
GTKWAVE  ?= gtkwave

SIM_DIR  := sim
WAVE_DIR := sim/waveforms

SYNC_SRC := rtl/sync_2ff.v tb/tb_sync_2ff.v
EDGE_SRC := rtl/sync_2ff.v rtl/edge_detect.v tb/tb_edge_detect.v

.PHONY: help dirs clean sim_sync test_sync wave_sync sim_edge test_edge wave_edge test

help:
	@echo "Targets:"
	@echo "  help        show this text"
	@echo "  sim_sync    compile and run the sync_2ff testbench (writes sim/waveforms/sync_2ff.vcd)"
	@echo "  test_sync   as sim_sync, and fail if ALL TESTS PASSED is not printed"
	@echo "  wave_sync   run sim_sync, then open the waveform in GTKWave"
	@echo "  sim_edge    compile and run the edge_detect testbench (writes sim/waveforms/edge_detect.vcd)"
	@echo "  test_edge   as sim_edge, and fail if ALL TESTS PASSED is not printed"
	@echo "  wave_edge   run sim_edge, then open the waveform in GTKWave"
	@echo "  test        run all module tests"
	@echo "  clean       remove compiled files and logs (waveforms are kept)"

dirs:
	mkdir -p $(SIM_DIR) $(WAVE_DIR)

sim_sync: dirs
	$(IVERILOG) -g2012 -Wall -o $(SIM_DIR)/sync_2ff.out $(SYNC_SRC)
	$(VVP) $(SIM_DIR)/sync_2ff.out | tee $(SIM_DIR)/sync_2ff.log

test_sync: sim_sync
	@grep -q "ALL TESTS PASSED" $(SIM_DIR)/sync_2ff.log && echo "sync_2ff: OK" || (echo "sync_2ff: FAILED" && exit 1)

wave_sync: sim_sync
	$(GTKWAVE) $(WAVE_DIR)/sync_2ff.vcd &

sim_edge: dirs
	$(IVERILOG) -g2012 -Wall -o $(SIM_DIR)/edge_detect.out $(EDGE_SRC)
	$(VVP) $(SIM_DIR)/edge_detect.out | tee $(SIM_DIR)/edge_detect.log

test_edge: sim_edge
	@grep -q "ALL TESTS PASSED" $(SIM_DIR)/edge_detect.log && echo "edge_detect: OK" || (echo "edge_detect: FAILED" && exit 1)

wave_edge: sim_edge
	$(GTKWAVE) $(WAVE_DIR)/edge_detect.vcd &

test: test_sync test_edge

clean:
	rm -f $(SIM_DIR)/*.out $(SIM_DIR)/*.log
