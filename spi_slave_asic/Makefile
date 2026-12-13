# SPI slave ASIC module

IVERILOG ?= iverilog
VVP      ?= vvp
GTKWAVE  ?= gtkwave

SIM_DIR  := sim
WAVE_DIR := sim/waveforms

SYNC_SRC := rtl/sync_2ff.v tb/tb_sync_2ff.v

.PHONY: help dirs clean sim_sync test_sync wave_sync

help:
	@echo "Targets:"
	@echo "  help        show this text"
	@echo "  sim_sync    compile and run the sync_2ff testbench (writes sim/waveforms/sync_2ff.vcd)"
	@echo "  test_sync   as sim_sync, and fail if ALL TESTS PASSED is not printed"
	@echo "  wave_sync   run sim_sync, then open the waveform in GTKWave"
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

clean:
	rm -f $(SIM_DIR)/*.out $(SIM_DIR)/*.log
