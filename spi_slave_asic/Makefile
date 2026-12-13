# SPI slave ASIC module
# Skeleton only. Simulation targets are added together with the first module.

IVERILOG ?= iverilog
VVP      ?= vvp
GTKWAVE  ?= gtkwave

RTL_DIR  := rtl
TB_DIR   := tb
SIM_DIR  := sim
WAVE_DIR := sim/waveforms

.PHONY: help dirs clean

help:
	@echo "Targets:"
	@echo "  help   show this text"
	@echo "  dirs   create the simulation output directory"
	@echo "  clean  remove compiled simulation files (waveforms are kept)"
	@echo "Simulation targets are added with the first module."

dirs:
	mkdir -p $(SIM_DIR) $(WAVE_DIR)

clean:
	rm -f $(SIM_DIR)/*.out
