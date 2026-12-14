# SPI slave ASIC module

Standalone SPI slave for a 130 nm ASIC. Internal system clock 26 MHz, SPI mode 0, 16-bit frame (1 R/W bit, 7 address bits, 8 data bits). The SPI pins are asynchronous to the internal clock, so the design samples them with the internal clock (oversampling).

Scope: the SPI module only. Nothing radio-specific is part of this project.

Status: project skeleton, preliminary architecture, and modules 1 to 3 (`sync_2ff`, `edge_detect`, `reset_sync`) written. Their testbenches have not been run yet (`make results` runs all three). The register-bank architecture is documented in `docs/register_bank_architecture.md`. The two-week report is `docs/progress_report_2026-12-14.md`. Modules are implemented one at a time, each with its own document, diagram, testbench and results.

## Directory structure

| Directory | Content |
|---|---|
| `rtl/` | Synthesizable Verilog, one module per file |
| `tb/` | Testbenches (Icarus Verilog now, cocotb later) |
| `docs/` | Markdown documentation. Start with `docs/architecture.md` |
| `docs/modules/` | One document per module, written from `docs/module_template.md` |
| `docs/img/` | Images used by the documents (timing diagrams, GTKWave screenshots) |
| `diagrams/` | Editable Draw.io files (`.drawio`). Open them at https://app.diagrams.net or in the Draw.io desktop app |
| `sim/waveforms/` | Simulation waveform files (`.vcd`, `.gtkw`) kept for documentation |

## How to read the documentation

The documents are written for analog and mixed-signal engineers. Verilog knowledge is not needed. Each module document explains what physically exists on the chip (flip-flops, gates, wires), how it behaves in time, and what to check in layout and test.

Reading order:

1. `docs/architecture.md`: the whole module at system level.
2. `docs/open_decisions.md`: everything that is not confirmed yet (TBD).
3. `docs/modules/README.md`: list and order of the module documents.

## Conventions

- Boolean equations: `·` is AND, `+` is OR, `!A` is NOT A.
- `TBD` means not confirmed. Nothing marked TBD is a specification.
- A value taken from an analysis and not from a requirement is marked "preliminary".

## Make targets

Run `make help`. `make test_sync`, `make test_edge` and `make test_reset` run the module testbenches. `make results` runs all of them and writes `sim/test_summary.txt`.

## Tools

Verilog, Icarus Verilog (`iverilog -g2012`, `vvp`), GTKWave, Make. Cocotb is introduced later.
