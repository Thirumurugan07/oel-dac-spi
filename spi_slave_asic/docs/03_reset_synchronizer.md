# Module 3: `reset_sync`, reset synchronizer (asynchronous assertion, synchronous release)

Status: RTL and testbench written. The testbench has not been run yet, because the workspace where it was written has no Verilog simulator. Run `make test_reset` and fill in section 10.

Source file: `../rtl/reset_sync.v`
Testbench: `../tb/tb_reset_sync.v`
Diagram: `../diagrams/reset_sync.drawio`
Waveform: `../sim/waveforms/reset_sync.vcd` (created by the testbench, opens in GTKWave)

Confirmed by the supervisor (see `open_decisions.md`): 26 MHz `ref_clk`, reset input `por_n` with asynchronous assertion and synchronous release. This module implements exactly that. Decision D5 is closed by it.

## 1. Purpose

The chip has one reset input, `por_n` (power-on reset, active low). It comes from outside and has no relation to the clock. A reset has two edges, and they need different treatment.

Assertion (`por_n` falls) must work at any time, even before the clock runs. So it is applied directly, without waiting for a clock edge.

Release (`por_n` rises) is dangerous if it is also asynchronous. Every flip-flop with a reset has a recovery time and a removal time, like setup and hold, measured between the reset release and the clock edge. If `por_n` rises close to a clock edge, some flip-flops leave reset at this edge and some at the next one, or one becomes metastable. The state machine then starts in a state that does not exist. The fix is to release the reset in step with the clock, in a way that cannot be close to an edge for any flip-flop that uses it.

`reset_sync` produces the internal reset `rst_n`: it falls immediately with `por_n`, and it rises only right after a clock edge. All other modules use `rst_n` and never `por_n`.

## 2. Physical hardware structure

- Two D flip-flops, FF1 and FF2, in series, on the same clock. Both have an asynchronous clear, active low (the pin is called RN or RESET_B in cell libraries).
- The D input of FF1 is tied to logic 1.
- `por_n` goes to the clear pins of both flip-flops. It goes to no other input.
- `rst_n` is the Q output of FF2.

No other gates. Flip-flop count: 2. No logic may be placed between FF1 and FF2, as in `sync_2ff`. The two flip-flops must stay adjacent in layout, and synthesis must not merge or retime them.

Mapping to the library `sg13g2_stdcell`: both flip-flops are expected to map to an asynchronous-reset D flip-flop cell of the library. The exact cell is chosen by synthesis and is to be confirmed in the LibreLane netlist.

## 3. Structural diagram

Editable file: `../diagrams/reset_sync.drawio`. Open it at https://app.diagrams.net.

The red arrows are the asynchronous clears. The blue path is the constant 1 moving through the two flip-flops. The black arrows are the clock.

## 4. Inputs and outputs

| Signal | Direction | Width | Clock domain | Active level | Description |
|---|---|---|---|---|---|
| `clk` | in | 1 | | rising edge | 26 MHz reference clock (`ref_clk` at chip level) |
| `por_n` | in | 1 | asynchronous | low | Power-on reset from outside the block. May change at any time |
| `rst_n` | out | 1 | `clk` (release), asynchronous (assertion) | low | Internal reset for every other module |

There are no parameters. The polarity (active low) follows the supervisor's signal name `por_n`.

## 5. Operating principle

While `por_n` is low, both flip-flops are held at 0. `rst_n` is 0. This does not depend on the clock. Even a stopped clock does not matter.

When `por_n` goes high, the clears let go. Nothing else happens yet. At the next rising clock edge FF1 takes the constant 1. At the following edge FF2 takes FF1, so `rst_n` becomes 1. Therefore `rst_n` rises at the second rising clock edge after `por_n` rose. That is 1 to 2 clock periods after `por_n`, which is 38.46 ns to 76.92 ns at 26 MHz. It depends on where in the clock period `por_n` happened to rise.

If `por_n` falls again, both flip-flops clear at once. So `rst_n` can fall in the middle of a clock period. That is allowed: flip-flops treat an asynchronous clear as a command that wins over the clock.

A very short `por_n` pulse is stretched. The clear acts for as long as the pulse lasts, but after it ends `rst_n` still needs two clock edges to come back. So `rst_n` is low for at least one clock period, even if `por_n` was low only for a few nanoseconds. (A pulse shorter than the minimum pulse width of the clear pin of the cell may not clear the flip-flop at all. The value is in the library data and is not known here.)

Why two flip-flops and not one: if `por_n` rises very close to a clock edge, FF1 can become metastable. That is a recovery violation of its clear pin. FF1 has a whole clock period to settle before FF2 looks at it, the same argument as in `01_synchronizer.md`. The difference from a data synchronizer is that this can happen only at a reset release, not continuously. So the failure probability per power-up is small, but it is not zero, and the circuit is cheap.

Why the output of FF2 is safe for the rest of the chip: `rst_n` changes right after a clock edge, like any other flip-flop output. For all flip-flops that use it, the release is an ordinary synchronous signal with a full clock period minus clock-to-output and wire delay before the next edge. Static timing analysis checks this as the recovery and removal arcs of the flip-flop clear pins.

### Waveform

![Timing of por_n, FF1 and rst_n](img/reset_sync_timing.svg)

## 6. Boolean equations

Normal operation (`por_n` = 1), values after each rising clock edge:

- `ff1_next = 1`
- `ff2_next = ff1`

Asynchronous override, true at any time:

- `por_n = 0` forces `ff1 = 0` and `ff2 = 0` immediately.

Output:

- `rst_n = ff2`

Written as one expression valid for both cases at a clock edge: `ff1_next = por_n`, `ff2_next = por_n · ff1`.

State table (before the clock edge, after the clock edge), with `por_n` = 1 held:

| ff1 | ff2 | next ff1 | next ff2 | `rst_n` now | Meaning |
|---|---|---|---|---|---|
| 0 | 0 | 1 | 0 | 0 | Just released. Still in reset |
| 1 | 0 | 1 | 1 | 0 | One edge after release. Still in reset |
| 1 | 1 | 1 | 1 | 1 | Released. Stays here |
| 0 | 1 | | | | Cannot occur. Only the clears can make ff1 = 0 while ff2 = 1, and they clear both |

## 7. Timing diagrams

See the figure in section 5. In numbers, at 26 MHz (T = 38.462 ns), if `por_n` rises `p` ns after a rising clock edge:

| Quantity | Value |
|---|---|
| First clock edge after the release | `T - p` after `por_n` |
| `rst_n` rises (second edge) | `2T - p` after `por_n` |
| Range | more than T and at most 2T: 38.46 ns to 76.92 ns |
| `rst_n` falls after `por_n` falls | no clock needed, only the clear delay of the cell (TBD, library) |

These numbers do not include the clock-to-output delay of FF2. The testbench checks `2T - p` for nine values of `p`.

## 8. Implementation explanation

```verilog
always @(posedge clk or negedge por_n) begin
    if (!por_n) ff1 <= 1'b0;
    else        ff1 <= 1'b1;
end

always @(posedge clk or negedge por_n) begin
    if (!por_n) ff2 <= 1'b0;
    else        ff2 <= ff1;
end

assign rst_n = ff2;
```

`always @(posedge clk or negedge por_n)` describes a flip-flop with an asynchronous clear: the block runs on a clock edge, or when `por_n` falls. The `if (!por_n)` branch is the clear. The other branch is the normal clocked behaviour. Two separate blocks keep the two flip-flops visibly separate, as in `sync_2ff`.

A simulation detail. If a testbench starts `por_n` at 0 at time 0, there is no falling edge, and the clear only happens at the first clock edge. The testbench therefore starts `por_n` at 1 and then drives it to 0. Hardware has no such effect.

### Review of the existing modules against the reset architecture

The existing modules were not changed. This is what was checked.

| Module | Reset pin | Result |
|---|---|---|
| `sync_2ff` | `rst_n`, asynchronous clear to `RESET_VALUE`, both stages | Compatible. Connect `rst_n` from `reset_sync`. No code change |
| `edge_detect` | `rst_n`, asynchronous clear of the delay flip-flop to `RESET_VALUE` | Compatible. `RESET_VALUE` must equal the reset value of the synchronizer in front of it, which is already the rule in `02_edge_detection.md` |
| Receive path of the prototype, `../../rtl/spi_slave.v` (synchronizers, edge pulses, 16-bit shift register, 5-bit bit counter) | `rst_n`, asynchronous clear, same idle levels (SCLK 0, CS_n 1, MOSI 0) | Compatible. Idle levels match the `RESET_VALUE` choices. Not changed |
| `../../rtl/reg_bank.v`, `../../rtl/dac_reg.v` | `rst_n`, asynchronous clear to the register reset values | Compatible |

Findings from the review, none of which needs a code change now:

1. `sync_2ff.v` and `edge_detect.v` still say "PROVISIONAL (D5)" in their comments. D5 is now decided. The comments are outdated, the behaviour is correct. They can be updated in a later cleanup, if you want them changed.
2. `../../docs/spec.md` (the older DAC block draft) lists `rst_n` as a chip input pin. With this architecture the pin is `por_n`, and `rst_n` is internal. The draft is out of date.
3. During reset the synchronizers hold their reset values, so a pin that is not idle is not seen until the release. After the release the synchronizer shows the real level. For CS_n low, the edge detector then gives one falling-edge pulse (test 7). Whether a frame that is already running when the reset ends should be accepted is not decided (D12).
4. All flip-flops use an asynchronous clear fed from one net. At layout, `rst_n` needs a buffer tree. It must be checked by static timing analysis for recovery and removal at every flip-flop. The delay of the tree is on the critical side of this check.
5. `por_n` itself is not filtered. A short glitch on the pin would reset the chip. Pad type and filtering are not known (D11).
6. Scan test: the asynchronous clear must be controllable in test mode. This has to be agreed with whoever does test insertion (D18).

## 9. Real-world ASIC constraints

- `por_n` is an input from outside, so it passes through an input pad. Whether the pad has a Schmitt trigger or a filter, and the minimum pulse width the chip must accept, are not known (D11).
- Recovery and removal timing at every clear pin is checked by static timing analysis. `por_n` to the clear pins of FF1 and FF2 is an asynchronous path and needs an explicit exception. The path from FF2 to the clear pins of all other flip-flops is synchronous and is checked normally.
- Placement: FF1 and FF2 next to each other, with no logic between them, same clock net. As for `sync_2ff`, the tools must not merge them with other flip-flops or move logic between them (don't touch on both).
- Fan-out of `rst_n` is the whole chip. Insert the buffer tree after FF2. Never place the synchronizer flip-flops after the tree.
- One clock domain, so one `reset_sync` is enough. A second clock domain would need its own.
- Area: 2 flip-flops. Negligible against the budget of 0.1 mm².
- The release of the reset takes 1 to 2 clock periods after `por_n`. The first SPI edge must not arrive before that. This is a system requirement for the master and is not yet written down (open with D1).

## 10. Verification procedure and results

Run from the project root:

```
make test_reset    # compile, run, check for ALL TESTS PASSED
make wave_reset    # same, then open sim/waveforms/reset_sync.vcd in GTKWave
make results       # all three module tests, writes sim/test_summary.txt
```

The testbench `../tb/tb_reset_sync.v` connects `reset_sync` to the three `sync_2ff` and the two `edge_detect` of the SPI receive path, all on the same clock and the same `rst_n`. The pins idle at SCLK = 0, CS_n = 1, MOSI = 0.

| Test | What it checks | Expected | Result |
|---|---|---|---|
| 1. Power-up | `por_n` falls at 5 ns, before the first clock edge | `rst_n` low at once. Synchronizers at 0, 1, 0. No edge pulses | not run |
| 2. Hold | Five clock periods with `por_n` low | `rst_n` stays low | not run |
| 3. Release | Nine release phases from 0.5 to 38 ns after a clock edge | `rst_n` rises once, at the second clock edge after `por_n`, `2T - p` later, between 1 and 2 periods. No edge pulse anywhere with idle pins | not run |
| 4. Assertion | Seven assertion phases, `por_n` falls between clock edges | `rst_n` falls at the same instant | not run |
| 5. Stopped clock | Clock stopped, `por_n` falls, rises, then the clock restarts | `rst_n` falls with the clock stopped, stays low after `por_n` rises, rises once after the clock runs | not run |
| 6. Short pulse | `por_n` low for 3 ns, no clock edge inside | `rst_n` low for more than one clock period, one release, at a clock edge | not run |
| 7. Pin not idle | CS_n low during reset, then release | Synchronizer ignores the pin in reset. After release, exactly one falling CS_n pulse. No other pulse. One rising pulse when CS_n goes high | not run |

Result: not run. The testbench was reviewed by reading only. After running, replace "not run" with the result, and record the date and the Icarus Verilog version.

Waveform: `sim/waveforms/reset_sync.vcd`. In GTKWave add `clk`, `por_n`, `u_rs.ff1`, `rst_n`, `sclk_s`, `cs_s`, `cs_fall`.

What RTL simulation cannot show: recovery and removal violations, metastability of FF1, the delay of the buffer tree, and glitches on the reset net. These need timing analysis of the real netlist.

## 11. Known limitations and unresolved design decisions

- The pad behaviour and filtering of `por_n`, and its minimum pulse width, are not known (D11).
- What the SPI slave does when the reset ends with CS_n already low is not decided (D12).
- Reset of the scan flip-flops in test mode is not decided (D18).
- The clear pulse width, the clear-to-output delay and the recovery and removal times come from the library and are not known here.
- Only one clock domain is covered.
- The testbench has not been run.
