# diagrams

Editable Draw.io files.

Open a `.drawio` file at https://app.diagrams.net (File, Open from, Device) or with the Draw.io desktop app. Edit it there and save it back to the same file.

| File | Content |
|---|---|
| `spi_slave_architecture.drawio` | Preliminary structure of the complete SPI slave: datapath, control path, clock and reset distribution |
| `synchronizer.drawio` | Structure of `sync_2ff` with D, Q and clock terminals |

Rules:

- One file per module, named `<module>.drawio`, as soon as the module exists.
- Dashed boxes mean TBD or not yet specified.
- Every diagram shows the clock domain boundary and the reset path.
- When a diagram changes, also update the exported image in `docs/img/` if the document uses one.
