# Open decisions and unconfirmed items

Everything in this list is TBD. Nothing here may be treated as a specification. Each item names who must confirm it and which modules it affects. Update the status column when it is confirmed, and record the source (person and date).

## Not confirmed

| ID | Item | Working assumption used in drafts | Who confirms | Affects |
|---|---|---|---|---|
| D1 | Maximum SPI frequency (SCLK) | None. Preliminary analysis only, see `architecture.md` | Supervisor / system owner | Synchronizers, edge detection, MISO path, test plan |
| D2 | R/W bit polarity (which level means write) | None. Documents write "write level" and "read level" | Supervisor | Frame control, register interface |
| D3 | Bit order (MSB first or LSB first), and field order in the frame | Frame drawn with fields R/W, address, data in transmission order. Bit order inside fields TBD | Supervisor | Shift register, frame control, all timing diagrams |
| D4 | Register map (addresses, names, access types, reset values) | None. This project has no registers of its own | Supervisor / system owner | Register interface, verification |
| D5 | Reset strategy (asynchronous, synchronous, or asynchronous assert with synchronous release; reset source and polarity) | None. `sync_2ff` contains a PROVISIONAL asynchronous active-low clear, marked in the source, only so that simulation starts from a known state | Supervisor / physical design | Every module with flip-flops, top level |
| D6 | MISO timing requirements (output delay after SCLK edge, hold, high-impedance when CS is inactive, pad type) | None. MISO is not designed yet | Supervisor / pad owner | MISO output stage |

## Fixed by the task (given, not assumed)

| Item | Value |
|---|---|
| Technology | 130 nm |
| Internal system clock | 26 MHz |
| SPI mode | 0 |
| Frame | 16 bits: 1 R/W bit, 7 address bits, 8 data bits |
| SPI to internal clock relation | Asynchronous |
| Architecture (preliminary) | Oversampling with the internal clock |

## Further open points found while writing the architecture

| ID | Question | Why it matters |
|---|---|---|
| D7 | What must the module do when CS goes high before 16 clocks? (Working assumption in drafts: drop the frame, no write. Not confirmed.) | Frame control, verification |
| D8 | What must the module do when more than 16 clocks arrive while CS is low? | Frame control, verification |
| D9 | Are SPI inputs filtered or Schmitt-trigger at the pad? Is there glitch protection on SCLK and CS? | Synchronizers, risk of false edges |
| D10 | Is one frame per CS low period required, or can several frames follow without CS going high? | Frame control, shift register |
