# tb

Testbenches. One testbench per module, named `tb_<module>.v`, plus later one for the complete SPI slave.

Conventions:

- Each testbench prints one line per check and a final `ALL TESTS PASSED` or `FAILED`.
- Each testbench writes its waveform to `sim/waveforms/<module>.vcd`.
- A tick helper waits for a whole number of internal clock periods, so signal changes never fall on a clock edge by accident.
- Cocotb tests are added in a `cocotb/` subdirectory later.

Contents: `tb_sync_2ff.v` (see `docs/01_synchronizer.md`), `tb_edge_detect.v` (see `docs/02_edge_detection.md`), `tb_reset_sync.v` (see `docs/03_reset_synchronizer.md`).
