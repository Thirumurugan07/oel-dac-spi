# Module documents

One document per module, written from `docs/module_template.md`. The list and the order below are a preliminary proposal. They follow the structure in `docs/architecture.md` and may change.

Rule: one module at a time. A module is done when its document, diagram, testbench and verification results exist. The next module starts after that.

| Order | Module | Purpose (short) | Document | Status |
|---|---|---|---|---|
| 1 | `sync_2ff` | Two flip-flop synchronizer for one asynchronous input bit. Used three times (SCLK, MOSI, CS_n) | `../01_synchronizer.md` | RTL and testbench written, not yet run |
| 2 | `edge_detect` | Turns a synchronized level into one-clock pulses on rising and falling edges | `../02_edge_detection.md` | RTL and testbench written, not yet run |
| 3 | `spi_rx_shift` | Collects 16 bits and counts them | not started | not started |
| 4 | `spi_frame_ctrl` | Decides when a frame is complete, produces the write strobe, address and data | not started | not started |
| 5 | `spi_slave` | Top level that connects modules 1 to 4 | not started | not started |
| 6 | `spi_miso` | Read path and MISO output stage | not started | blocked by open decisions D1, D2, D3, D4, D6 |
| 7 | `reset_sync` | Reset synchronizer: asynchronous assertion, synchronous release of `por_n` (D5 closed) | `../03_reset_synchronizer.md` | RTL and testbench written, not yet run |
| 8 | `register_bank` | Configurable registers: slices, write-data bus, decoder, read multiplexer, shadow, override | `../register_bank_architecture.md` | architecture and diagram only, no RTL. Blocked by D4, D13 to D17 |

Prior work: an earlier prototype of the receive path (synchronizers, edge pulses, shift register, bit counter) was written outside this project, in `../../rtl/spi_slave.v` with the testbench `../../tb/spi_slave_tb.v`. It is kept unchanged. Its test results are not claimed here, because they were not re-run in this step. Each module will be rewritten or migrated here, documented, and re-verified in its own step.
