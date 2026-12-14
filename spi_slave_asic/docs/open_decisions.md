# Open decisions and unconfirmed items

Everything in this list is TBD. Nothing here may be treated as a specification. Each item names who must confirm it and which modules it affects. Update the status column when it is confirmed, and record the source (person and date).

## Not confirmed

| ID | Item | Working assumption used in drafts | Who confirms | Affects |
|---|---|---|---|---|
| D1 | Maximum SPI frequency (SCLK) | None. Preliminary analysis only, see `architecture.md` | Supervisor / system owner | Synchronizers, edge detection, MISO path, test plan |
| D2 | R/W bit polarity (which level means write) | None. Documents write "write level" and "read level" | Supervisor | Frame control, register interface |
| D3 | Bit order (MSB first or LSB first), and field order in the frame | Frame drawn with fields R/W, address, data in transmission order. Bit order inside fields TBD | Supervisor | Shift register, frame control, all timing diagrams |
| D4 | Register map (addresses, names, access types, reset values) | None. This project has no registers of its own | Supervisor / system owner | Register interface, verification |
| D6 | MISO timing requirements (output delay after SCLK edge, hold, high-impedance when CS is inactive, pad type) | None. MISO is not designed yet | Supervisor / pad owner | MISO output stage |

## Confirmed by the supervisor

Source: stated by Thiru on 14.12.2026 as confirmed by the supervisor, unless a different source is named. Update this table when more is confirmed.

| ID | Item | Value | Affects |
|---|---|---|---|
| D5 (closed) | Reset strategy | Input `por_n`, asynchronous assertion, synchronous release. Implemented by `reset_sync` (`03_reset_synchronizer.md`). Polarity active low, from the signal name `por_n` | Every module with flip-flops |
| C1 | Reference clock | 26 MHz, called `ref_clk` at chip level. Modules use the port name `clk` | All |
| C2 | Cell library | `sg13g2_stdcell` | Synthesis, area, timing |
| C3 | Flow | LibreLane | Synthesis, place and route, checks |
| C4 | Area | Total digital block area budget 0.1 mm² (100 000 µm²) | Number of registers, shadow registers, all blocks |
| C5 | Converters | 8-bit DAC, 4-bit ADC, 8-bit registers (stated by Thiru earlier from the supervisor) | Register bank |
| C6 | Register count | As many configurable registers as possible (stated by Thiru earlier from the supervisor). Limited by C4 | Register bank, D17 |
| C7 | Scope | Radio-specific functions are outside the current work | Whole project |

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

## Open points from the reset and register-bank work (14.12.2026)

| ID | Question | Why it matters |
|---|---|---|
| D11 | `por_n` pad: Schmitt trigger or filter? Minimum pulse width that must reset the chip? Is there an on-chip power-on-reset cell as well? | A glitch on the pin resets the chip. Very short pulses may not clear the flip-flops |
| D12 | If the reset ends while CS_n is already low, should the slave accept that frame, or wait until CS_n has been high once? (Today it sees a falling CS_n edge after the release.) | Frame control |
| D13 | What produces the `update` strobe for shadow registers (a write to a commit bit, the rising edge of CS_n, something else)? Which registers are shadowed? | Register bank, frame control |
| D14 | What does a read return for a shadowed register while shadow and active differ? What does a read return while manual override is off (register value or the effective output)? | Register bank read path |
| D15 | Manual override: value of MANUAL_EN after reset, one enable per register or per field, glitch-free switching needed, where `auto_in` is synchronized | Register bank, analog interface |
| D16 | Access types beyond RW and RO, value read from reserved bits, response to a write to an RO or unmapped address, read of an unmapped address (prototype: write ignored, read 0x00) | Register bank, verification |
| D17 | Number of registers N, and the split of the 0.1 mm² budget between the SPI engine, the bank and other digital blocks | Area, register bank |
| D18 | Test: scan insertion, and how the asynchronous reset is controlled in test mode | `reset_sync`, all flip-flops |
