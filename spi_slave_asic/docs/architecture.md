# SPI slave: preliminary system architecture

Status: preliminary. Nothing in this document has been implemented or simulated as a complete SPI slave. Items marked TBD are not confirmed, see `open_decisions.md`. Documented modules: `sync_2ff` (`01_synchronizer.md`), `edge_detect` (`02_edge_detection.md`), `reset_sync` (`03_reset_synchronizer.md`). The register bank behind the SPI engine is described in `register_bank_architecture.md`. Updated 14.12.2026 with the supervisor's confirmed requirements (section 1.1).

Preserved specifications: SPI mode 0, 26 MHz internal clock, 16-bit frame (1 R/W bit, 7 address bits, 8 data bits), internal-clock oversampling.

## 0. How to read this document for non-Verilog readers

- A flip-flop is an edge-triggered storage element: at each rising edge of the clock it copies its D input to its Q output and holds it until the next edge. Everything in this module is built from flip-flops and simple gates.
- "Clock domain" means the group of flip-flops that share one clock. This module has one: the internal 26 MHz clock `clk`. The SPI pins come from outside and have no fixed phase relation to it. They are asynchronous.
- Notation in equations: `·` is AND, `+` is OR, `!A` is NOT A. A name ending in `_sync` is a signal after the two-flip-flop synchronizer. A name ending in `_d` is a one-clock delayed copy.
- Colours in the diagram: blue is the data path, green is the control path, grey dashed is a provisional or unresolved interface, black is the clock and reset distribution.

## 1. Purpose

The module receives commands from an external SPI controller and presents them to the chip's register interface as a clean, synchronous write strobe with address and write data. For a read command it takes the read data from the register interface and sends it back on MISO.

It exists because the SPI pins are asynchronous to the internal clock. Feeding them straight into flip-flops of the internal clock risks metastability and false edges. The architecture therefore samples every SPI pin with the internal clock, cleans it up, and does all processing in the internal clock domain. This is called oversampling: the internal clock is much faster than SCLK, so SCLK is treated as ordinary data.

### 1.1 Confirmed chip-level requirements

Source: supervisor, as stated by Thiru on 14.12.2026. The full table with the other confirmed items is in `open_decisions.md`.

| Item | Value |
|---|---|
| Reference clock | 26 MHz, `ref_clk` |
| Reset | `por_n`, asynchronous assertion, synchronous release |
| Cell library | `sg13g2_stdcell` |
| Flow | LibreLane |
| Area | total digital block area budget 0.1 mm² (100 000 µm²) |
| Scope | no radio-specific implementation in the current work |

### 1.2 Reset architecture

`por_n` is the only reset input. It goes to `reset_sync` (`03_reset_synchronizer.md`), two flip-flops with asynchronous clear that deliver `rst_n`. `rst_n` falls at once when `por_n` falls, and rises right after a clock edge, 1 to 2 clock periods after `por_n` rises. Every other flip-flop in the SPI engine and in the register bank has an asynchronous clear driven by `rst_n`. No module uses `por_n` directly. `reset_sync` sits outside the dashed SPI module boundary in the diagram, because the register bank uses the same `rst_n`.

Existing modules (`sync_2ff`, `edge_detect` and the receive path of the prototype `../../rtl/spi_slave.v`) already have an active-low asynchronous clear called `rst_n`. They are compatible and are not changed. The review is in `03_reset_synchronizer.md`, section 8.

### 1.3 Register bank

The register interface on the right of the diagram is a configurable register bank: identical slices, one per register, a shared write-data bus, an address decoder, a read multiplexer, register fields with access permissions and write masks, optional shadow registers, and optional manual override of outputs. It is described in `register_bank_architecture.md` and drawn in `../diagrams/register_bank.drawio`. The register map is not decided (D4).

### 1.4 Receive path of the prototype

The repository root holds a prototype receive path in `../../rtl/spi_slave.v`: three synchronizers, delayed copies for edge pulses, a 16-bit shift register that shifts MOSI in on `sclk_rising` (MSB first), and a 5-bit bit counter that counts while CS_n is low. It has no outputs yet (no address, data or write strobe), and no frame controller. It is kept unchanged. This project's `sync_2ff` and `edge_detect` are the cleaned-up, documented versions of its first two blocks. The shift register and bit counter remain to be migrated and documented as modules of this project, one at a time.

## 2. Physical hardware structure

All flip-flops use the internal clock `clk` (called `ref_clk` at chip level). There is no second clock and no clock derived from SCLK. Every sequential block receives `clk` and `rst_n` from one common distribution (black in the diagram). `rst_n` is made by `reset_sync` from the pin `por_n` (section 1.2).

| Block | Type | Flip-flops (preliminary estimate) | Other logic |
|---|---|---|---|
| `reset_sync` | control | 2 | none |
| 3 x `sync_2ff` (SCLK, CS_n, MOSI) | data and control | 2 each, 6 in total | none between the two stages |
| Edge detector | control | 1 delayed copy of synchronized SCLK | 2 gates (AND with one inverted input) for rising and falling pulse |
| Bit counter | control | 4 or 5, width TBD | incrementer, clear |
| Frame controller | control | a few state and strobe flip-flops, count TBD | AND/OR gates for the enables and the write strobe |
| 16-bit RX shift register | data | 16 | 16 two-input multiplexers (hold or shift) |
| Command decode | control | none or few, TBD | combinational decode of header bits |
| 8-bit TX shift register | data | 8 | 8 multiplexers (load, shift or hold) |
| MISO output stage | TBD | TBD | pad and enable TBD (D6) |

All counts are planning estimates, not design results.

Area budget. The confirmed budget is 0.1 mm² for all digital blocks. The SPI engine above is a few tens of flip-flops. The register bank dominates as the number of registers grows: 8 flip-flops per register, 16 with a shadow register, plus one hold multiplexer per flip-flop (no clock gating). The area of one flip-flop and gate is in the library data for `sg13g2_stdcell` and is not known here. The area has to be taken from the LibreLane synthesis report. How many registers fit is open (D17). The bank cost table is in `register_bank_architecture.md`, section 9.

## 3. Structural diagram

Editable file: `../diagrams/spi_slave_architecture.drawio`. Open it at https://app.diagrams.net.

The module boundary is the dashed purple rectangle. Everything inside it is the SPI protocol engine. The external SPI controller (left) and the register interface (right) are outside it.

### 3.1 Corrections to the previous diagram, and why

The earlier diagram drew the module as one chain: synchronizers, edge detection, shift register, frame control, output. That is wrong, because the signals take different routes. Each correction below states what changed and why.

| # | Correction | Purpose |
|---|---|---|
| 1 | Three independent two-stage synchronizers for SCLK, MOSI and CS_n | Each pin is asynchronous and independent. One synchronizer per pin is required. They must not share flip-flops. |
| 2 | Synchronized SCLK goes only to the edge detector | SCLK is used to decide when to act. It is a timing reference and carries no data. |
| 3 | Synchronized MOSI goes directly to the RX shift register | MOSI is data. It must not pass through control logic, which would add delay and could misalign it with the SCLK edge pulse. MOSI and SCLK have the same synchronizer latency, so they stay aligned. |
| 4 | Synchronized CS_n goes directly to the frame controller | CS_n marks the frame boundaries. The frame controller needs its level, and its edges. |
| 5 | Rising and falling edge pulses go to the frame controller | The frame controller times every action from these pulses. |
| 6 | Frame controller drives `rx_shift_en`, `cnt_en`, `cnt_clr`, `tx_load`, `tx_shift_en` and `reg_we` | The datapath blocks do not decide anything. One controller sequences them. This is the control/datapath split. |
| 7 | Bit counter returns `bit_pos, done` to the frame controller | The controller must know where it is in the frame, for header timing and for frame completion. |
| 8 | RX shift register and bit counter are separate blocks | They do different jobs: the register stores data, the counter keeps position. They are verified separately. |
| 9 | Command decode block between the RX shift register and the frame controller and register interface | The R/W bit and the address are known after the first 8 bits. Decoding them then, and not at the end of the frame, allows a read to be evaluated within the same frame. The write data comes from the completed 16-bit frame. |
| 10 | 8-bit TX shift register loaded in parallel from `reg_rdata` | MISO sends bits one at a time. The register interface provides the data in parallel. The shift register converts it. |
| 11 | TX shift register feeds the MISO output stage | Separates the data conversion from the pad behaviour, which is TBD (D6). |
| 12 | Common `clk` and `rst_n` distribution to every sequential block | Shows that there is one clock domain and one reset source. The reset source is `reset_sync`, see section 1.2. |
| 13 | Register interface outside the module boundary | The SPI engine produces `reg_we`, `reg_addr`, `reg_wdata` and takes `reg_rdata`. It does not contain registers. The register map is not part of this project (D4). |
| 14 | Module boundary redrawn around all internal blocks | Only the external controller and the register interface are outside. The MISO output stage is inside. The `spi_miso` pin leaves through the boundary. |
| 15 | Blue data, green control, grey dashed provisional, black clock and reset | The paths can be told apart at a glance. |
| 16 | Rearranged blocks, wider gutters, jump arcs at crossings | No overlapping blocks. A few crossings remain, all with the clock and reset distribution, which has to reach blocks in every row. |

## 4. Inputs and outputs

### Top-level pins

| Signal | Direction | Width | Clock domain | Active level | Description |
|---|---|---|---|---|---|
| `clk` | in | 1 | | rising edge | Internal system clock, 26 MHz (`ref_clk` at chip level) |
| `por_n` | in | 1 | asynchronous | low | Power-on reset. Goes to `reset_sync`, which makes the internal `rst_n` |
| `spi_sclk` | in | 1 | asynchronous | | SPI clock. Idle low in mode 0 |
| `spi_cs_n` | in | 1 | asynchronous | low | Chip select |
| `spi_mosi` | in | 1 | asynchronous | | Controller to peripheral data |
| `spi_miso` | out | 1 | TBD (D6) | | Peripheral to controller data |

### Register interface (outside the module)

| Signal | Direction | Width | Clock domain | Description |
|---|---|---|---|---|
| `reg_we` | out | 1 | `clk` | Write enable, one clock wide, when a complete write frame has arrived |
| `reg_addr` | out | 7 | `clk` | Register address from the header |
| `reg_wdata` | out | 8 | `clk` | Write data from the completed frame. Valid while `reg_we` is high |
| `reg_rdata` | in | 8 | `clk` | Read data for the addressed register. Timing TBD (D6) |

### Internal signals

| Signal | From | To | Kind | Description |
|---|---|---|---|---|
| `sclk_sync` | SCLK synchronizer | Edge detector | control | Synchronized SCLK |
| `cs_n_sync` | CS_n synchronizer | Frame controller | control | Synchronized chip select |
| `mosi_sync` | MOSI synchronizer | RX shift register | data | Synchronized MOSI |
| `sclk_rise`, `sclk_fall` | Edge detector | Frame controller | control | One-clock pulses |
| `rx_shift_en` | Frame controller | RX shift register | control | Shift one bit in |
| `cnt_en`, `cnt_clr` | Frame controller | Bit counter | control | Count, clear |
| `bit_pos`, `done` | Bit counter | Frame controller | control | Position in the frame, and completion |
| `rx_data` | RX shift register | Command decode | data | Parallel contents, 16 bits |
| `hdr_valid`, `is_read` | Command decode | Frame controller | control | Header decoded. Command type. Polarity of R/W TBD (D2) |
| `tx_load`, `tx_shift_en` | Frame controller | TX shift register | control | Load read data, shift one bit out |
| `tx_bit` | TX shift register | MISO output stage | data | Serial output bit |

## 5. Operating principle

1. Idle. CS_n is high. The bit counter is held cleared.
2. Frame start. The controller pulls CS_n low. After synchronization the frame controller sees it, releases the counter clear, and starts listening.
3. Bits. The controller sends 16 SCLK pulses. In mode 0, SCLK idles low, the controller changes MOSI while SCLK is low, and the slave samples MOSI at the rising SCLK edge. For each `sclk_rise` the frame controller issues `rx_shift_en` and `cnt_en`. The RX shift register takes in `mosi_sync` and the counter advances.
4. Header. After the first 8 bits, the R/W bit and the 7 address bits are in the RX shift register. The command decode block reports `hdr_valid` and `is_read`, and puts `reg_addr` on the register interface. For a read, the register interface can now present `reg_rdata` for that address while the frame is still running. The frame controller issues `tx_load` and `tx_shift_en`. The exact bit position where the first MISO bit appears is TBD (D6).
5. Frame complete. After the 16th rising edge, the RX shift register holds the whole frame. If the command is a write, `reg_we` pulses for one clock with `reg_addr` and `reg_wdata` valid.
6. Frame end. The controller raises CS_n. The module returns to idle. If CS_n rises before 16 clocks, the frame is dropped and no write occurs (working assumption, D7).

Frame layout, in transmission order: 1 R/W bit, 7 address bits, 8 data bits. Bit order within the fields is TBD (D3). R/W polarity is TBD (D2).

Timing of one frame at the pins:

![Frame timing, mode 0](img/frame_timing_mode0.svg)

### Latency of the oversampling approach (preliminary analysis)

The synchronizer alone adds between 1 and 2 clock periods (38.46 to 76.92 ns at 26 MHz), derived in `01_synchronizer.md`. The edge pulse adds one more stage before the registers act. In total an SCLK edge has an effect 2 to 3 internal clock periods after it happens at the pin, about 77 to 115 ns.

CS_n, SCLK and MOSI take the same path, so they keep their relative timing, within about one clock period of uncertainty from the asynchronous sampling.

### Frequency limit (preliminary, not a specification)

Each SCLK phase must last long enough that the synchronizer cannot miss it. A rule of thumb is at least 2 internal clock periods per phase, so an SCLK period of at least 4 internal clock periods. At 26 MHz this gives a write-path limit near 6.5 MHz. Pad skew, pad filtering and margin are not included. The read path needs a lower limit because MISO changes only after the synchronization latency above. The real maximum SPI frequency is TBD (D1).

## 6. Boolean equations

Signals are single bits unless noted. Registers update at the rising edge of `clk`.

Synchronizers (one per pin, see `01_synchronizer.md`): each `X_sync` equals `X` delayed by two clock edges.

Delayed copy and edge pulses (combinational, one clock wide):

- `sclk_sync_d` is `sclk_sync` one clock earlier
- `sclk_rise = sclk_sync · !sclk_sync_d`
- `sclk_fall = !sclk_sync · sclk_sync_d`

Frame controller, receive side (preliminary):

- `frame_active = !cs_n_sync`
- `rx_shift_en = frame_active · sclk_rise`
- `cnt_en = rx_shift_en`
- `cnt_clr = !frame_active` (counter held at zero while CS_n is high)

Shift register: when `rx_shift_en = 1`, `rx_data_next = {rx_data[14:0], mosi_sync}`. Otherwise `rx_data_next = rx_data`.

Header and completion, for a 4-bit `bit_pos` that counts the bits already shifted in (0 to 15 during the frame):

- `hdr_valid = frame_active · b3`, where `b3` is the top bit of `bit_pos`. It becomes 1 when the 8th bit has been shifted in and stays 1 for the rest of the frame.
- `reg_we_next = rx_shift_en · (bit_pos = 15) · is_write`, where `(bit_pos = 15)` is `b3 · b2 · b1 · b0`. The write enable is registered, so it rises in the same clock in which the 16th bit enters the shift register, and `rx_data` is complete while `reg_we` is high.
- `is_write = hdr_valid · (R/W bit = write level)`. The write level is TBD (D2). `is_read` is its counterpart.

Transmit side: `tx_load`, `tx_shift_en` and their timing are TBD (D6). The only fixed statement is that the TX shift register is loaded in parallel from `reg_rdata`, 8 bits, and shifts one bit at a time to `tx_bit`.

Counter behaviour beyond 16 clocks is open (D8). A 4-bit counter wraps and would repeat `bit_pos = 15`.

## 7. Timing diagrams

`img/frame_timing_mode0.svg` shows the pins for one 16-bit frame in mode 0. The internal-signal timing diagrams (synchronizer chain, edge pulses, enables, `reg_we`) will be drawn together with the module documents from real simulation waveforms, so they show what the hardware does. The synchronizer timing is in `01_synchronizer.md`.

## 8. Implementation explanation

Three modules exist in this project: `sync_2ff`, `edge_detect` and `reset_sync` (`../rtl/`). The prototype receive path (shift register, bit counter) is in the repository root and is not yet migrated (section 1.4). The remaining blocks are implemented one at a time. Planned structure: one small module per block in the diagram, and a top level that only connects them. The module list and order are in `modules/README.md`.

## 9. Real-world ASIC constraints

General points that apply to this architecture. Numbers specific to this project are TBD.

- Metastability and synchronizer placement: see `01_synchronizer.md`, sections 5 and 9.
- Only single-bit signals cross the clock boundary. Several asynchronous bits are never sampled as a group, because they can be captured at different edges. That is why all SPI bits are shifted in serially after synchronization.
- Reset. Asynchronous reset assertion is simple, but its release is asynchronous to the clock. A violation of reset recovery or removal time can leave flip-flops in different states. A reset synchronizer at the top level is the usual remedy. `reset_sync` does this: asynchronous assertion, synchronous release (confirmed, D5 closed). Remaining points: pad filtering of `por_n` (D11), frame behaviour after reset (D12), scan (D18).
- Input pads. SCLK, CS_n and MOSI come through pads. Their threshold behaviour, filtering and ESD structures affect edge quality. Slow or noisy edges on SCLK can create false edges. Whether the pads have Schmitt-trigger inputs or filters is TBD (D9).
- Hold timing inside the clock domain is handled like in any synchronous design by static timing analysis. The paths from the pins to the first synchronizer flip-flops are asynchronous and need an explicit exception agreed with physical design.
- MISO. The output driver and its enable (high impedance when CS_n is inactive) depend on the pad cell. TBD (D6).
- Test. Scan insertion replaces flip-flops with scan flip-flops that have an extra input multiplexer. The synchronizer flip-flops need special treatment.
- There is no clock gating in this architecture.

## 10. Verification procedure and results

Verification is planned per module and for the complete SPI slave. `sync_2ff`, `edge_detect` and `reset_sync` have testbenches (`01_synchronizer.md`, `02_edge_detection.md`, `03_reset_synchronizer.md`), written but not yet run in an environment with a simulator. No complete-slave test has been run.

Planned tests at module level:

| Module | Test | Expected | Result |
|---|---|---|---|
| `sync_2ff` | see `01_synchronizer.md` | | see there |
| `edge_detect` | see `02_edge_detection.md` | | see there |
| `reset_sync` | see `03_reset_synchronizer.md` | | see there |
| RX shift register and bit counter | 16 enables shift in a known pattern, the counter counts, the counter clears when CS_n is inactive | Register equals the pattern | not run |
| Frame controller and command decode | A write frame gives exactly one `reg_we` with the right address and data. A read frame gives none. An early CS_n rise gives none. The header is decoded after 8 bits | As described | not run |
| TX shift register | Parallel load, then serial shift | Bits leave in the order decided in D3 | not run, blocked by D3, D6 |

Planned tests at top level (SPI master model in the testbench):

| Test | Expected | Result |
|---|---|---|
| Write frame at slow SCLK | `reg_we`, `reg_addr`, `reg_wdata` correct | not run |
| Write frames at several SCLK frequencies up to the limit under study | Correct up to the limit, failure mode documented beyond it | not run |
| Early CS_n rise, more than 16 clocks, back-to-back frames | Behaviour as decided in D7, D8, D10 | not run |
| SCLK, CS_n and MOSI changes at random phases relative to `clk` | No wrong write | not run |
| Reset during a frame | Module returns to idle | not run |

## 11. Known limitations and unresolved design decisions

- Maximum SPI frequency, R/W polarity, bit order, register map and MISO timing are TBD. See D1 to D4 and D6 in `open_decisions.md`. The reset strategy is confirmed (D5 closed). New open points from the reset and register-bank work are D11 to D18.
- Read-response timing (when the first MISO bit appears relative to the header) is not decided. The diagram shows the TX path as provisional for that reason.
- Behaviour for an early CS_n rise, for more than 16 clocks, and for several frames per CS_n period is not confirmed (D7, D8, D10).
- Pad behaviour and glitch protection are not known (D9).
- The flip-flop counts and the frequency limit are planning estimates from a paper analysis. They have not been confirmed by synthesis or simulation.
- The architecture assumes SCLK is much slower than the internal clock. If an SCLK close to the internal clock frequency is ever required, a different architecture is needed. The decision rests on D1.
