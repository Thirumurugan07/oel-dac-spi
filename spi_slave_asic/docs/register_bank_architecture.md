# Register bank architecture (configurable registers)

Status: architecture and documentation only. No register-bank RTL is part of this step. The register map (which registers, which addresses, which fields) is not confirmed (D4). Everything below describes the structure that holds for any map, and what has to be decided to fill it.

Diagram: `../diagrams/register_bank.drawio`. Where it sits in the SPI slave: `../diagrams/spi_slave_architecture.drawio` (box "Register bank" on the right).

Out of scope: radio-specific functions. The bank only provides generic configurable registers. What the outputs control is up to the other blocks.

## 1. Purpose

The SPI slave turns a 16-bit frame into three things: a register address, 8 bits of write data and a write strobe. The register bank is the block behind them. It stores configuration values in registers, hands them to the analog and digital blocks of the chip, and returns a register's content when the master reads.

The supervisor asked for as many configurable registers as possible. So the bank is built from identical slices, one per register. A new register costs one more slice, and the shared blocks (address decoder, read multiplexer, write-data bus) grow only a little.

## 2. Physical hardware structure

Per register slice:

- 8 flip-flops for the active value (the one the rest of the chip sees).
- Optionally 8 more flip-flops for a shadow value (section 5.5).
- A write mask: for each bit one AND-OR gate that decides whether the bit takes the write data or keeps its value. In hardware this is one small multiplexer per bit in front of the flip-flop D input. There is no clock gating (see `architecture.md`), so every flip-flop that can be written has this hold-or-load multiplexer.
- Optionally an override multiplexer, one 2:1 multiplexer per output bit, and one flip-flop for the MANUAL_EN field (section 5.6).

Shared by all slices:

- The write-data bus, 8 wires, driven by the SPI engine and connected to all slices.
- The address decoder, 7 address bits in, one select line per register out.
- The read multiplexer, 8 bits wide, N registers in.

Flip-flop count for N registers: 8N without shadow registers, 16N with them, plus the MANUAL_EN flip-flops. Section 9 relates this to the area budget.

## 3. Structural diagram

Editable file: `../diagrams/register_bank.drawio`. Open it at https://app.diagrams.net.

Blue is data, green is control, grey dashed is provisional. Slice 0 is drawn in detail. The other slices have the same structure.

## 4. Inputs and outputs

| Signal | Direction | Width | Clock domain | Description |
|---|---|---|---|---|
| `clk` | in | 1 | | 26 MHz reference clock |
| `rst_n` | in | 1 | `clk` | Internal reset from `reset_sync` |
| `reg_addr` | in | 7 | `clk` | Register address from the SPI engine |
| `reg_wdata` | in | 8 | `clk` | Write data. The same 8 wires go to every slice. Valid while `reg_we` is high |
| `reg_we` | in | 1 | `clk` | One-clock write strobe |
| `reg_rdata` | out | 8 | `clk` | Read data of the addressed register. Timing is not decided (D6) |
| `update` | in | 1 | `clk` | Moves shadow values to the active registers. Source not decided (D13) |
| `auto_in[i]` | in | 8 per overridable register | `clk` | Value from an automatic source outside the bank. Must already be in the `clk` domain |
| `cfg_out[i]` | out | 8 per register | `clk` | Register output to the rest of the chip |
| `status_in[i]` | in | 8 per read-only status register | `clk` | Values read back, for example a converter result. Not used until such registers exist |

`reg_addr`, `reg_wdata` and `reg_we` are the existing signals of the SPI engine (`architecture.md`, register interface). Nothing new is required from the SPI side.

## 5. Operating principle

### 5.1 Register fields

A register is 8 bits wide. It is divided into fields. A field is a group of adjacent bits with one name, one access type and one reset value. For example a 1-bit enable, a 4-bit gain, or the full 8 bits of a converter code. Bits that belong to no field are reserved.

A register has the access type of each of its fields, so one register may hold a writable field next to a read-only one.

### 5.2 Access permissions

The access types the structure supports without extra hardware:

| Type | Meaning | Hardware |
|---|---|---|
| RW | Read and write | Write mask bit = 1 |
| RO | Read only, writes have no effect | Write mask bit = 0. The bit is driven by a constant or by a `status_in` wire |
| Reserved | Reads 0 (assumption, see D16), writes have no effect | Write mask bit = 0, constant 0 on the read path |

Other types, for example write-one-to-clear or write-only, would need extra gates. They are listed as candidates only, and none is used (D16).

### 5.3 Write masks

Each register has a constant 8-bit mask `WMASK`. A 1 means the bit is writable, a 0 means it is not. The mask is derived from the field access types and is fixed at design time.

A write to a register changes only the bits with mask 1. Written to a bit that is masked, the data is dropped and the old value stays. This is how an RO bit "ignores" a write without any extra control signal. A register with `WMASK` = 0x00 is entirely read-only.

### 5.4 Address decoder and shared write-data bus

A frame carries a 7-bit address, so up to 128 registers can exist. The decoder compares `reg_addr` with the address of each register and raises exactly one select line `sel[i]`. The write enable of slice `i` is `sel[i]` AND `reg_we`.

The write data is not routed to the selected slice. It goes to all slices on the same 8 wires. Only the slice whose write enable is high loads it. The others see the data on their inputs and keep their value. So the decoder carries only N select lines, and the data path needs no multiplexing on the write side.

Consequences of the shared bus: each bus wire drives N gate inputs. For large N this needs a buffer tree, and its delay counts in the timing of the write path (section 9).

An address that belongs to no register raises no select line. A write to it has no effect, and a read of it returns 0x00. This is what the prototype `../../rtl/reg_bank.v` does. It is not a confirmed requirement (D16).

### 5.5 Shadow registers

Without a shadow register a write changes the output at once. If a configuration needs several registers changed together (for example two parts of one setting), the outputs pass through intermediate values, one write after another.

A shadow register removes that. The write goes to the shadow register of the slice. The active register, which drives `cfg_out`, does not change. Later a single `update` strobe copies all shadow values to the active registers in one clock cycle. All outputs change together.

Whether a slice has a shadow register is chosen per register at design time. A register without one writes directly into the active register. A shadow register costs 8 more flip-flops and 8 more hold multiplexers per register, so it is used only where simultaneous change matters.

Not decided: what produces `update` (D13) and what a read returns while shadow and active differ (D14).

### 5.6 Manual override

Some outputs can be driven either from the register (manual) or from an automatic source outside the bank (automatic). A MANUAL_EN field, one bit, selects it. When MANUAL_EN is 1 the output is the register value. When it is 0 the output is `auto_in`. The select is applied bit by bit with one 2:1 multiplexer per output bit.

The automatic source is not part of this bank, and radio-specific sources are out of scope.

Points that matter for hardware and are not decided (D15): the value of MANUAL_EN after reset (which source drives the output at power-up), whether one MANUAL_EN serves a register or a single field, and whether the output must change without glitches when the select changes. `auto_in` must be synchronous to `clk`. If its source is in another clock domain, it needs its own synchronization.

## 6. Boolean equations

Notation as elsewhere in the project: `·` is AND, `+` is OR, `!` is NOT. `i` is the register index, `b` is the bit index 0 to 7, `k` is the address bit 0 to 6. `ADDR_i,k` is bit `k` of the constant address of register `i`.

Decoder (one select per register):

- `sel_i = Π over k of m_i,k`, where `m_i,k = reg_addr[k]` if `ADDR_i,k = 1`, and `m_i,k = !reg_addr[k]` if `ADDR_i,k = 0`. That is a 7-input AND of address bits or inverted address bits.
- `wr_en_i = sel_i · reg_we`

Write mask and hold, per bit, for a slice with shadow register:

- `shadow_i[b]_next = wr_en_i · WMASK_i[b] · reg_wdata[b] + (!wr_en_i + !WMASK_i[b]) · shadow_i[b]`

The check: write enabled and bit writable gives the write data. Write enabled and bit masked gives the old value. No write enable gives the old value.

Active register:

- With shadow register: `active_i[b]_next = update · shadow_i[b] + !update · active_i[b]`
- Without shadow register: the same expression as for the shadow above, with `active_i` in place of `shadow_i`. There is no separate shadow.

Override multiplexer, per output bit:

- `cfg_out_i[b] = MANUAL_EN_i · active_i[b] + !MANUAL_EN_i · auto_in_i[b]`
- For a register without override: `cfg_out_i[b] = active_i[b]`

Read multiplexer, per bit, as a selection with the same one-hot lines as the write decoder (an AND-OR structure, no second address comparison):

- `reg_rdata[b] = Σ over i of sel_i · rd_i[b]`
- `rd_i[b]` is `active_i[b]`, or `shadow_i[b]`, or `status_in_i[b]`, or a constant, depending on the field. Which one is read for shadowed registers is not decided (D14).
- An unmapped address has all `sel_i = 0`, so `reg_rdata = 0x00`.

Reset: every flip-flop clears asynchronously with `rst_n` to the reset value of its field. The values are part of the register map (D4).

## 7. Timing diagrams

The signal timing of a write follows `architecture.md`: `reg_we` is one clock wide and `reg_wdata` is stable while it is high, so the registers load at the clock edge that ends the `reg_we` cycle. The `update` strobe is not drawn, because its source is not decided. Waveforms of the bank will be recorded from simulation when RTL exists.

## 8. Implementation explanation

There is no register-bank RTL in this step. The existing prototype `../../rtl/reg_bank.v` (three registers, written as a case statement) shows the principle but is not the structure above: it has no write mask, no shadow register and no override, and it reads the registers through a case statement.

The target structure is one small module for a slice, parameterized by its address, `WMASK`, reset values, and whether it has a shadow register or an override, and a top module that instantiates the slices, the decoder and the read multiplexer. A generate loop over a table of registers allows the map to be changed in one place.

### Contents of the current prototype (not a confirmed register map)

| Address | Name | Fields | Access | Reset | Source |
|---|---|---|---|---|---|
| 0x00 | ID | [7:0] | RO | 0xA5 | `reg_bank.v` |
| 0x01 | CTRL | [0] dac_en, [1] adc_en, [7:2] reserved | RW, RW, reserved | 0, 0 | `reg_bank.v` |
| 0x03 | DAC_CODE | [7:0] | RW | 0x00 | `reg_bank.v` |

The older draft `../../docs/spec.md` disagrees with this table: it puts DAC_CODE at 0x00, a one-bit CTRL at 0x01 and ID at 0x03. The two sources have to be reconciled when the map is decided (D4). The 4-bit converter result input `adc_result` of `reg_bank.v` is not read yet. It would be a read-only status field.

## 9. Real-world ASIC constraints

Area budget. The supervisor confirmed a total digital area of 0.1 mm², which is 100 000 µm², with the cell library `sg13g2_stdcell` and the flow LibreLane. The register bank is the part of the design that grows with the number of registers, so it is the main user of this budget. The costs per register are:

| Option | Flip-flops per register | Extra gates per register |
|---|---|---|
| Plain register | 8 | 8 hold multiplexers (write mask) and 8 read AND gates |
| With shadow register | 16 | 16 hold multiplexers, 8 read AND gates |
| With override | +1 (MANUAL_EN) | 8 output multiplexers |

The area of one flip-flop and of the gates is in the cell library data and in the synthesis report. It is not stated here because it is not known without the library. The method is: synthesize one slice with LibreLane, read its area, then multiply. The area of the digital part so far is only a few tens of flip-flops (section 2 of `architecture.md`) and is not the problem. The number of registers N is. Choosing N and the number of shadowed or overridable registers is an open decision (D17).

Write path timing. The path from `reg_we` through the decoder and the write mask to the flip-flops is one clock period (38.46 ns). The decoder adds a 7-input AND, `reg_wdata` fans out to N slices. For large N the shared bus needs buffers. All of that is checked by static timing analysis.

Read path. The read multiplexer is an AND-OR over N inputs. The width grows with N. When the read data is needed within the same frame (header after 8 bits), the multiplexer delay limits how soon the first MISO bit can be loaded. This couples to D6.

Reset. All flip-flops use `rst_n` from `reset_sync`. Reset values are fixed per field.

Outputs to analog blocks. `cfg_out` bits that change together (for example the 8 bits of a DAC code) can glitch if the active register is written with one flip-flop switching earlier than the others, or if the override multiplexer changes its select. A shadow register with a single update strobe, and registering the output after the override multiplexer, are the usual remedies. Whether the analog side needs it is to be asked of the analog team (D15).

Test. Scan insertion replaces each flip-flop with a scan flip-flop. The hold multiplexer of the write mask and the scan multiplexer are different functions, and both need area.

## 10. Verification procedure and results

No bank RTL exists, so nothing is run. The plan, for when the slice and the bank are written:

| Test | Expected | Result |
|---|---|---|
| Write to each register, read back | Value equals the write data under the mask | not run |
| Write to a bit with mask 0 | Bit unchanged | not run |
| Write to an unmapped address | No register changes | not run |
| Read of an unmapped address | Value decided in D16 | not run |
| Shadow register: write, check `cfg_out`, assert `update` | `cfg_out` unchanged until `update`, then all registers change in the same clock | not run |
| Override: switch MANUAL_EN with different register and `auto_in` values | Output follows the selected source, reset value as decided in D15 | not run |
| Reset | All registers at their reset values, including MANUAL_EN | not run |
| Back-to-back writes to different registers | Each register holds its own value | not run |

The existing prototype testbench `../../tb/reg_bank_tb.v` covers the three prototype registers. It has not been re-run in this step.

## 11. Known limitations and unresolved design decisions

- The register map is not decided (D4). Prototype and draft disagree.
- Update strobe source and shadow read-back (D13, D14).
- Override reset default, granularity and glitch behaviour (D15).
- Access types beyond RW and RO, and the response to a write to an RO or unmapped address (D16).
- Number of registers and the split of the 0.1 mm² budget (D17).
- Scan and reset behaviour in test mode (D18).
- Timing of the read response (D6).
- Radio-specific registers and functions are outside this document.
