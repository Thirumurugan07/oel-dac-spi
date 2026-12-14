# diagrams

Editable Draw.io files.

Open a `.drawio` file at https://app.diagrams.net (File, Open from, Device) or with the Draw.io desktop app. Edit it there and save it back to the same file.

| File | Content |
|---|---|
| `spi_slave_architecture.drawio` | Preliminary structure of the complete SPI slave: datapath, control path, clock and reset distribution |
| `synchronizer.drawio` | Structure of `sync_2ff` with D, Q and clock terminals |
| `edge_detector.drawio` | Structure of `edge_detect` with the two synchronizer flip-flops, the delay flip-flop and the AND and NOT gates |
| `reset_sync.drawio` | Structure of `reset_sync`: two flip-flops with asynchronous clear |
| `register_bank.drawio` | Register bank architecture: decoder, shared write-data bus, register slice with write mask, shadow register, active register and override multiplexer, read multiplexer |

Rules:

- One file per module, named `<module>.drawio`, as soon as the module exists.
- Dashed boxes mean TBD or not yet specified.
- Every diagram shows the clock domain boundary and the reset path.
- When a diagram changes, also update the exported image in `docs/img/` if the document uses one.
