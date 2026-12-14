# rtl

Synthesizable Verilog. One module per file, file name equals module name (for example `spi_sync.v`).

Rules for every file here:

- Synchronous design on the internal clock `clk`. No other clock exists.
- Only the reset strategy confirmed in `docs/open_decisions.md` may be used. Until then, new modules state their reset style in their module document.
- No latches. Every combinational block assigns every output in every branch.
- No delays (`#`) and no `initial` blocks in RTL.
- Each module has a document in `docs/modules/` and a testbench in `tb/` before it is called done.

Contents: `sync_2ff.v`, `edge_detect.v`, `reset_sync.v`.
