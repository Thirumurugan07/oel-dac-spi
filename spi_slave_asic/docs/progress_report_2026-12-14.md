# Progress report, SPI slave and register bank (digital side)

Period: 30.11.2026 to 14.12.2026. Prepared 14.12.2026 by Thiru. Repository `oel-dac-spi`. Repository activity in the period: 06.12, 13.12, 14.12.

## Summary

The digital block now has a documented architecture, three documented modules (two synchronizer stages, an edge detector, a reset synchronizer) and an architecture for the configurable register bank. The supervisor's requirements for clock, reset, library, flow and area are recorded. Test results are not available yet: the new testbenches were written and reviewed, but none could be run where they were written. The first thing to do is run them (section 3).

## 1. Completed

| Item | State | Where |
|---|---|---|
| Prototype: `dac_reg`, `reg_bank` (ID, CTRL, DAC_CODE), `spi_slave` receive path (synchronizers, edge pulses, 16-bit shift register, bit counter), testbenches | Written 15.11 and 06.12. Kept unchanged | `rtl/`, `tb/` in the repository root |
| SPI slave architecture, with separate data and control paths, three synchronizers, frame controller, command decode, TX path | Document and Draw.io diagram done. Reset box and register-bank box added 14.12 | `docs/architecture.md`, `diagrams/spi_slave_architecture.drawio` |
| `sync_2ff` | RTL, testbench, 11-section document, diagram | `rtl/`, `tb/`, `docs/01_synchronizer.md` |
| `edge_detect` | RTL, testbench, document, diagram | `docs/02_edge_detection.md` |
| `reset_sync` (new, 14.12) | RTL, testbench with 7 tests, document, diagram, timing figure | `docs/03_reset_synchronizer.md` |
| Compatibility review of the existing modules with the reset architecture | Done. No code change needed. 6 findings listed | `docs/03_reset_synchronizer.md`, section 8 |
| Register-bank architecture (new, 14.12): slices, shared write-data bus, address decoder, read multiplexer, fields, access permissions, write masks, shadow registers, manual override | Document with equations, cost table and Draw.io diagram. No RTL | `docs/register_bank_architecture.md`, `diagrams/register_bank.drawio` |
| Open decisions list | D1 to D10 kept. D5 closed. D11 to D18 added. Confirmed requirements table C1 to C7 | `docs/open_decisions.md` |
| Makefile | Targets for the three testbenches and `make results` | `Makefile` |

"Completed" for a module means written and documented. It does not yet mean verified.

## 2. Architecture decisions

Confirmed by the supervisor: 26 MHz `ref_clk`. Reset input `por_n`, asynchronous assertion and synchronous release. Cell library `sg13g2_stdcell`. Flow LibreLane. Total digital area budget 0.1 mm². Radio-specific work is out of scope for now.

Design decisions taken in this work:

- One clock domain. The asynchronous SPI pins are sampled by the internal clock (oversampling). No derived clocks, no clock gating.
- One two-flip-flop synchronizer per pin (SCLK, CS_n, MOSI). Only single bits cross the boundary.
- Edge pulses are clock enables, not clocks.
- One reset synchronizer at chip level. Every other flip-flop uses its output `rst_n` with asynchronous clear. No module uses `por_n` directly.
- The register bank is built from identical slices. The write data goes to all slices on one shared 8-bit bus. Only the slice with its write enable loads it. The read multiplexer is an AND-OR over the same select lines as the write decoder.
- Write masks make read-only and reserved bits ignore writes without extra control signals.
- Shadow registers and manual override are options per register, because each costs area.

## 3. Test results

| Module | Command | Result |
|---|---|---|
| `sync_2ff` | `make test_sync` | not run yet |
| `edge_detect` | `make test_edge` | not run yet |
| `reset_sync` | `make test_reset` | not run yet |
| Prototype `dac_reg` | `make sim` in the repository root | commit message of 15.11 says the testbench passes (author's own report). Not re-run |
| Prototype `reg_bank`, `spi_slave` | their testbenches | written 06.12. Not re-run |

Why there are no results: the testbenches were written in a workspace that has no Verilog simulator, and no package installation is possible there. They were checked by reading the code and by dry-running the Makefile only. No pass or fail is claimed.

To fill this table, run in `spi_slave_asic` in the Docker terminal:

```
make results
cat sim/test_summary.txt
```

It prints one line per module, for example `reset_sync: ALL TESTS PASSED (NN checks)`, together with the date and the Icarus Verilog version. Paste the output here and replace the "not run yet" cells. If a test fails, the log is `sim/<module>.log`.

Paste of the actual output (fill in):

```
(sim/test_summary.txt)
```

## 4. Remaining work

In order:

1. Run `make results`, fix any failure, fill in the results tables in `docs/01`, `02` and `03`.
2. Migrate the 16-bit RX shift register and bit counter from the prototype into this project as a documented module with a testbench. Keep the prototype unchanged.
3. Frame controller and command decode, then the SPI slave top level (the prototype `spi_slave.v` has no outputs yet).
4. Register-bank RTL: one slice module and the bank, from the architecture, after the register map is fixed.
5. Synthesize with LibreLane (`sg13g2_stdcell`) and read the area. Compare with 0.1 mm².
6. MISO path (blocked by D1, D2, D3, D6).
7. cocotb testbenches. FPGA test when the SPI design is complete.
8. Optional cleanup: remove the outdated PROVISIONAL comments from `sync_2ff.v` and `edge_detect.v`.

## 5. Questions that need the supervisor

| ID | Question |
|---|---|
| D1 | Maximum SPI frequency |
| D2, D3 | R/W polarity and bit order (the prototype assumes MSB first and 1 = write, unconfirmed) |
| D4 | Register map. The prototype and the older draft `docs/spec.md` disagree on addresses |
| D6 | MISO timing and pad |
| D11, D12 | Filtering of `por_n`. Behaviour if reset ends while CS_n is low |
| D13 to D16 | Update strobe for shadow registers, read-back rules, manual override defaults, access types |
| D17 | Number of registers and the split of the 0.1 mm² budget |

## 6. Risks

- Nothing has been simulated in this period, so the written modules may contain errors that the first run will show.
- The area budget cannot be checked until the first synthesis run. The register count is the main driver.
- Several interface decisions (D1 to D4, D6) block the TX path and the register bank RTL.
