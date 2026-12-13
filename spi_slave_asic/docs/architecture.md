# SPI slave: preliminary system architecture

Status: preliminary. Nothing in this document has been implemented or simulated in this project yet. Items marked TBD are not confirmed, see `open_decisions.md`.

## 0. How to read this document for non-Verilog readers

- A flip-flop is an edge-triggered storage element: at each rising edge of the clock it copies its D input to its Q output and holds it until the next edge. Everything in this module is built from flip-flops and simple gates.
- "Clock domain" means the group of flip-flops that share one clock. This module has one: the internal 26 MHz clock `clk`. The SPI pins come from outside and have no fixed phase relation to it. They are asynchronous.
- Notation in equations: `·` is AND, `+` is OR, `!A` is NOT A. A name ending in `_s1`, `_s2` is a signal after one or two synchronizer flip-flops. A name ending in `_d` is a one-clock delayed copy.

## 1. Purpose

The module receives commands from an external SPI controller and presents them to the chip's register interface as a clean, synchronous write strobe with address and data. Later it will also return read data on MISO.

It exists because the SPI pins are asynchronous to the internal clock. Feeding them straight into flip-flops of the internal clock risks metastability and false edges. The architecture therefore samples every SPI pin with the internal clock, cleans it up, and does all processing in the internal clock domain. This is called oversampling: the internal clock is much faster than SCLK, so SCLK is treated as ordinary data.

## 2. Physical hardware structure

All flip-flops use the internal clock `clk`. There is no second clock and no clock derived from SCLK.

| Part | Flip-flops (preliminary) | Other logic |
|---|---|---|
| Input synchronizers | 2 per pin, for 3 pins (SCLK, CS, MOSI): 6 | none |
| Edge detection | 1 delayed copy for SCLK, 1 for CS: 2 | 4 two-input gates (AND with one inverted input) |
| Shift register | 16 | 16 two-input multiplexers (hold or shift) |
| Bit counter | 4 or 5, width TBD | incrementer, reset-to-zero path |
| Frame control | 1 write strobe, 7 address, 8 data: 16 outputs registered. A "done" flag may be added (D8) | AND gates, 4-input AND for the count compare |
| Reset synchronizer | TBD (D5) | |
| MISO stage | TBD (D6) | |

Rough total for the receive path: 40 to 45 flip-flops. This is an estimate for planning, not a design result.

## 3. Structural diagram

Editable file: `../diagrams/spi_slave_architecture.drawio`. Open it at https://app.diagrams.net.

The signal flow is: pins, synchronizers, edge detection, shift register and counter, frame control, register interface. Yellow dashed blocks (reset synchronizer, MISO stage) are not specified yet.

## 4. Inputs and outputs

### Top-level pins

| Signal | Direction | Width | Clock domain | Active level | Description |
|---|---|---|---|---|---|
| `clk` | in | 1 | | rising edge | Internal system clock, 26 MHz |
| `rst_n` | in | 1 | TBD (D5) | low (TBD) | Reset. Style and polarity are TBD |
| `spi_sclk` | in | 1 | asynchronous | | SPI clock. Idle low in mode 0 |
| `spi_cs_n` | in | 1 | asynchronous | low | Chip select |
| `spi_mosi` | in | 1 | asynchronous | | Controller to peripheral data |
| `spi_miso` | out | 1 | TBD (D6) | | Peripheral to controller data. Not designed yet |

### Register interface (internal side)

| Signal | Direction | Width | Clock domain | Description |
|---|---|---|---|---|
| `we` | out | 1 | `clk` | Write strobe, high for one clock period when a complete write frame has arrived |
| `addr` | out | 7 | `clk` | Register address from the frame. Valid while `we` is high |
| `wdata` | out | 8 | `clk` | Write data from the frame. Valid while `we` is high |
| `rdata` | in | 8 | `clk` | Read data from the register file. Used by the read path (TBD) |

The register map behind this interface is not part of this project (D4).

## 5. Operating principle

1. Idle. CS is high. The shift register and counter are idle and the counter is held at zero.
2. Frame start. The controller pulls CS low. After synchronization the module sees a falling edge on CS and starts listening.
3. Bits. The controller sends 16 SCLK pulses. In mode 0, SCLK idles low, the controller changes MOSI while SCLK is low, and the slave samples MOSI at the rising SCLK edge. At each rising edge (seen through the synchronizer) the module shifts the MOSI value into the shift register and increments the counter.
4. Frame complete. At the 16th rising edge the last bit is the one on `mosi_s2`, not yet in the shift register. The module forms the complete frame from the 15 stored bits plus `mosi_s2`. If the R/W bit has the write level, `we` is set for one clock and `addr` and `wdata` are loaded from the frame.
5. Frame end. The controller raises CS. The module returns to idle. If CS rises before 16 clocks, the frame is dropped and no write occurs (working assumption, D7).

Frame layout, in transmission order: 1 R/W bit, 7 address bits, 8 data bits. Bit order within the fields is TBD (D3). R/W polarity is TBD (D2).

Timing of one frame at the pins:

![Frame timing, mode 0](img/frame_timing_mode0.svg)

### Latency of the oversampling approach (preliminary analysis)

A pin edge reaches the first synchronizer flip-flop at the next clock edge (0 to 1 clock periods later) and the second one a period after that. The edge pulse is high for one period, and the registers that use it update at the end of it. In total an SCLK edge has an effect 2 to 3 internal clock periods after it happens at the pin, which is about 77 to 115 ns at 26 MHz (period 38.5 ns).

CS, SCLK and MOSI take the same path, so they keep their relative timing, within about one clock period of uncertainty from the asynchronous sampling.

### Frequency limit (preliminary, not a specification)

Each SCLK phase must last long enough that the synchronizer cannot miss it. A rule of thumb is at least 2 internal clock periods per phase, so an SCLK period of at least 4 internal clock periods. At 26 MHz this gives a write-path limit near 6.5 MHz. Pad skew, pad filtering and margin are not included. The read path needs a lower limit because MISO changes only after the synchronization latency above. The real maximum SPI frequency is TBD (D1).

## 6. Boolean equations

All signals are single bits unless noted. Registers update at the rising edge of `clk`. "`X_next`" is the value after the edge.

Synchronizers (one pair per pin):

- `sclk_s1_next = spi_sclk`, `sclk_s2_next = sclk_s1`
- `cs_n_s1_next = spi_cs_n`, `cs_n_s2_next = cs_n_s1`
- `mosi_s1_next = spi_mosi`, `mosi_s2_next = mosi_s1`

Delayed copies:

- `sclk_d_next = sclk_s2`
- `cs_n_d_next = cs_n_s2`

Edge pulses (combinational, one clock wide):

- `sclk_rising = sclk_s2 · !sclk_d`
- `sclk_falling = !sclk_s2 · sclk_d`
- `cs_falling = !cs_n_s2 · cs_n_d`
- `cs_rising = cs_n_s2 · !cs_n_d`

Shift enable:

- `shift_en = !cs_n_s2 · sclk_rising`

Shift register (16 bits) and bit counter:

- If `shift_en` is 1: `shift_reg_next = {shift_reg[14:0], mosi_s2}` and `count_next = count + 1`.
- If `shift_en` is 0: `shift_reg_next = shift_reg` and `count_next = count`, except that `count_next = 0` when `cs_n_s2 = 1`.

Frame complete and write strobe:

- `last_bit = shift_en · (count = 15)`. For a 4-bit counter, `(count = 15)` is `c3 · c2 · c1 · c0`.
- `frame = {shift_reg[14:0], mosi_s2}`: bit 15 is the first bit sent, bit 0 the last. The mapping of field bits to this vector depends on the bit order (D3).
- `we_next = last_bit · rw_is_write`, where `rw_is_write` is the first transmitted bit compared with the write level (D2).
- `addr_next = frame[address bits]` and `wdata_next = frame[data bits]`, loaded when `last_bit = 1`.

A counter that wraps at 16 would give a second `last_bit` if more than 16 clocks arrive. How to prevent this (done flag, saturating counter, or ignore) is open (D8).

## 7. Timing diagrams

`img/frame_timing_mode0.svg` shows the pins for one 16-bit frame in mode 0. The internal-signal timing diagram (synchronizer chain, edge pulses, `we`) will be drawn together with the first module documents, from the real simulation waveforms, so it shows what the hardware does.

## 8. Implementation explanation

Not applicable yet. No RTL exists in this project. Each module document will contain its own implementation explanation. Planned structure: one small module per block in the diagram, a top level that only connects them. The module list and order are in `modules/README.md`.

## 9. Real-world ASIC constraints

General points that apply to this architecture. Numbers specific to this project are TBD.

- Metastability. A flip-flop that samples an asynchronous signal near its clock edge can take longer than one period to settle. The second synchronizer flip-flop gives it one full period to resolve. The failure rate depends on the flip-flop's settling behaviour in the 130 nm library, which must be taken from library characterization. The value is TBD.
- Synchronizer placement. The two flip-flops of one synchronizer must be placed close together with no logic between them. A scan multiplexer or long wire between them reduces the settling time. Physical design must be told.
- Only single-bit signals cross the boundary. Several asynchronous bits are never sampled as a group, because they can be captured at different edges. That is why all SPI bits are shifted in serially after synchronization, and not captured in parallel.
- Reset. Asynchronous reset assertion is simple, but its release is asynchronous to the clock. A violation of reset recovery or removal time can leave flip-flops in different states. A reset synchronizer at the top level (asynchronous assert, synchronous release) is the usual remedy. The strategy is TBD (D5).
- Input pads. SCLK, CS and MOSI come through pads. Their threshold behaviour, filtering and ESD structures affect edge quality. Slow or noisy edges on SCLK can create false edges. Whether the pads have Schmitt-trigger inputs or filters is TBD (D9).
- Hold timing. Within the internal clock domain, paths between flip-flops need hold fixing like any synchronous design. Static timing analysis covers this. The asynchronous pin-to-first-flip-flop paths are excluded from normal timing checks, and need an explicit false-path or asynchronous constraint agreed with physical design.
- MISO. The output driver and its enable (high impedance when CS is inactive) depend on the pad cell. TBD (D6).
- Test. Scan insertion replaces flip-flops with scan flip-flops that have an extra input multiplexer. The synchronizer flip-flops need special treatment, see the placement point above.
- Power and area. With about 45 flip-flops the area is small compared with the rest of a chip. There is no clock gating in this architecture.

## 10. Verification procedure and results

Verification is planned per module, and also for the complete SPI slave. No test has been run in this project. The result column stays empty until it has.

Planned tests at module level:

| Module | Test | Expected | Result |
|---|---|---|---|
| `spi_sync` | A level change at the input appears at the output after 2 clock edges | Output delayed by exactly 2 clocks | not run |
| `spi_edge_detect` | Rising and falling edges give one-clock pulses, no pulse for a constant level | One pulse per edge | not run |
| `spi_rx_shift` | 16 clocks shift in a known pattern, counter counts, counter clears when CS is inactive | Register equals the pattern | not run |
| `spi_frame_ctrl` | A write frame gives exactly one `we` pulse with the right `addr` and `wdata`. A read frame gives none. An early CS rise gives none | As described | not run |

Planned tests at top level (SPI master model as a task in the testbench):

| Test | Expected | Result |
|---|---|---|
| Write frame at slow SCLK | `we`, `addr`, `wdata` correct | not run |
| Write frames at several SCLK frequencies up to the limit under study | Correct up to the limit, failure mode documented beyond it | not run |
| Early CS rise, more than 16 clocks, back-to-back frames | Behaviour as decided in D7, D8, D10 | not run |
| SCLK, CS and MOSI changes at random phases relative to `clk` | No wrong write | not run |
| Reset during a frame | Module returns to idle | not run |

Commands and tool versions will be recorded with the first results. Waveforms go to `../sim/waveforms/`.

## 11. Known limitations and unresolved design decisions

- Maximum SPI frequency, R/W polarity, bit order, register map, reset strategy and MISO timing are all TBD. See D1 to D6 in `open_decisions.md`.
- Behaviour for an early CS rise, for more than 16 clocks, and for several frames per CS period is not confirmed (D7, D8, D10).
- Pad behaviour and glitch protection are not known (D9).
- The flip-flop count and the frequency limit in this document are planning estimates from a paper analysis. They have not been confirmed by synthesis or simulation.
- The architecture assumes SCLK is much slower than the internal clock. It cannot support an SCLK close to or above the internal clock frequency. If that is ever required, a different architecture is needed (for example SCLK as a clock domain with a handshake across the boundary). The decision rests on D1.
