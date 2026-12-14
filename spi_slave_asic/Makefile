# SPI slave ASIC module

IVERILOG ?= iverilog
VVP      ?= vvp
GTKWAVE  ?= gtkwave

SIM_DIR  := sim
WAVE_DIR := sim/waveforms

SYNC_SRC := rtl/sync_2ff.v tb/tb_sync_2ff.v
EDGE_SRC := rtl/sync_2ff.v rtl/edge_detect.v tb/tb_edge_detect.v
RESET_SRC := rtl/reset_sync.v rtl/sync_2ff.v rtl/edge_detect.v tb/tb_reset_sync.v

.PHONY: help dirs clean sim_sync test_sync wave_sync sim_edge test_edge wave_edge sim_reset test_reset wave_reset test results

help:
	@echo "Targets:"
	@echo "  help        show this text"
	@echo "  sim_sync    compile and run the sync_2ff testbench (writes sim/waveforms/sync_2ff.vcd)"
	@echo "  test_sync   as sim_sync, and fail if ALL TESTS PASSED is not printed"
	@echo "  wave_sync   run sim_sync, then open the waveform in GTKWave"
	@echo "  sim_edge    compile and run the edge_detect testbench (writes sim/waveforms/edge_detect.vcd)"
	@echo "  test_edge   as sim_edge, and fail if ALL TESTS PASSED is not printed"
	@echo "  wave_edge   run sim_edge, then open the waveform in GTKWave"
	@echo "  sim_reset   compile and run the reset_sync testbench (writes sim/waveforms/reset_sync.vcd)"
	@echo "  test_reset  as sim_reset, and fail if ALL TESTS PASSED is not printed"
	@echo "  wave_reset  run sim_reset, then open the waveform in GTKWave"
	@echo "  test        run all module tests"
	@echo "  results     run all tests and write sim/test_summary.txt (for the progress report)"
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

sim_reset: dirs
	$(IVERILOG) -g2012 -Wall -o $(SIM_DIR)/reset_sync.out $(RESET_SRC)
	$(VVP) $(SIM_DIR)/reset_sync.out | tee $(SIM_DIR)/reset_sync.log

test_reset: sim_reset
	@grep -q "ALL TESTS PASSED" $(SIM_DIR)/reset_sync.log && echo "reset_sync: OK" || (echo "reset_sync: FAILED" && exit 1)

wave_reset: sim_reset
	$(GTKWAVE) $(WAVE_DIR)/reset_sync.vcd &

test: test_sync test_edge test_reset

# Runs every test (also when one fails) and writes one summary line per module.
results: dirs
	@: > $(SIM_DIR)/test_summary.txt
	@echo "Run: $$(date '+%Y-%m-%d %H:%M')" >> $(SIM_DIR)/test_summary.txt
	@$(IVERILOG) -V | head -1 >> $(SIM_DIR)/test_summary.txt
	@for m in sync_2ff edge_detect reset_sync; do \
	  case $$m in sync_2ff) src="$(SYNC_SRC)";; edge_detect) src="$(EDGE_SRC)";; reset_sync) src="$(RESET_SRC)";; esac; \
	  if $(IVERILOG) -g2012 -Wall -o $(SIM_DIR)/$$m.out $$src > $(SIM_DIR)/$$m.build.log 2>&1 && $(VVP) $(SIM_DIR)/$$m.out > $(SIM_DIR)/$$m.log 2>&1; then \
	    echo "$$m: $$(grep -E 'ALL TESTS PASSED|FAILED' $(SIM_DIR)/$$m.log | tail -1)" >> $(SIM_DIR)/test_summary.txt; \
	  else echo "$$m: BUILD OR RUN ERROR (see $(SIM_DIR)/$$m.build.log)" >> $(SIM_DIR)/test_summary.txt; fi; \
	done
	@cat $(SIM_DIR)/test_summary.txt

clean:
	rm -f $(SIM_DIR)/*.out $(SIM_DIR)/*.log
