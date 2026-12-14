# Module 1: `sync_2ff`, two-stage single-bit synchronizer

Status: RTL and testbench written. The testbench has not been run yet, because no Verilog simulator was available where it was written. Run `make test_sync` and fill in section 10.

Source file: `../rtl/sync_2ff.v`
Testbench: `../tb/tb_sync_2ff.v`
Diagram: `../diagrams/synchronizer.drawio`
Waveform: `../sim/waveforms/sync_2ff.vcd` (created by the testbench)

Provisional item: the reset of this module is a placeholder. See section 2.

## 1. Purpose

The SPI pins are asynchronous to the internal 26 MHz clock. This module takes one asynchronous bit and delivers it to the clock domain in a form that functional logic can use safely. The SPI slave uses three instances, one each for SCLK, MOSI and CS_n.

Without it, a pin that changes close to a clock edge can put a flip-flop into a metastable state, and the unsettled value can spread into the logic and corrupt the state of the chip.

The module is for single bits. A bus must never be synchronized by several copies of this module: the bits can be captured at different clock edges, and the receiver would see values that never existed.

## 2. Physical hardware structure

Two rising-edge-triggered D flip-flops connected in series, both on the same 26 MHz clock net.

- FF1 samples the asynchronous input `d_async`.
- FF2 samples the output of FF1.
- The output of FF1 connects to the D input of FF2 directly. There is no gate, buffer chain, multiplexer or scan multiplexer between them.
- FF1's output drives nothing but FF2. Only FF2's output (`q_sync`) is visible to functional logic.

Inside a standard-cell D flip-flop there are two latches in series (master and slave), each built from cross-coupled inverters and pass gates. The master follows the input while the clock is low, and holds it when the clock rises. The slave then passes the held value to the output. The consequence for this module is described in section 5.

Count: 2 flip-flops. Two instances with reset value 0 and one with reset value 1 are expected in the SPI slave, but the reset value is part of the provisional reset (below).

### PROVISIONAL reset implementation

The reset strategy is now confirmed (decision D5 closed on 14.12.2026): asynchronous assertion, synchronous release, produced by `reset_sync` (`03_reset_synchronizer.md`). The `rst_n` of this module is that output. The clear in this module is compatible with it and is unchanged. The comments in the RTL still say PROVISIONAL, which is outdated. The module works like this:

- Asynchronous, active-low reset input `rst_n`.
- Both flip-flops are cleared to `RESET_VALUE` while `rst_n` is low. The clear acts at once and does not wait for the clock.
- `RESET_VALUE` is a parameter (default 0). A chip select that is active low would idle at 1.

The reset values are the idle levels of the SPI pins in mode 0 (0 for SCLK and MOSI, 1 for CS_n). Places in the RTL that carry the old word PROVISIONAL are marked in the source.

## 3. Structural diagram

Editable file: `../diagrams/synchronizer.drawio`. Open it at https://app.diagrams.net.

![Structure of sync_2ff](img/sync_2ff_structure.svg)

Terminals: D (data in), Q (data out), the triangle is the clock input (rising edge), RN is the provisional asynchronous clear. The dashed grey line is the provisional reset. The black line is the clock.

## 4. Inputs and outputs

| Signal | Direction | Width | Clock domain | Active level | Description |
|---|---|---|---|---|---|
| `clk` | in | 1 | | rising edge | 26 MHz internal clock |
| `rst_n` | in | 1 | `clk` (release), asynchronous (assertion) | low | Asynchronous clear, driven by `reset_sync` |
| `d_async` | in | 1 | asynchronous | | Input to be synchronized |
| `q_sync` | out | 1 | `clk` | | Synchronized output (FF2) |
| `RESET_VALUE` | parameter | 1 | | | Value of `q_sync` in reset. Default 0. PROVISIONAL |

`ff1` is internal. It is not an output and must not be used by anything else.

## 5. Operating principle

### 5.1 Normal operation

Step by step, with `T` = 38.46 ns (one period of 26 MHz):

1. `d_async` changes at some arbitrary moment.
2. At the next rising clock edge, FF1 copies `d_async`. FF1's output changes shortly after that edge.
3. At the following rising edge, one period later, FF2 copies FF1's output. `q_sync` changes shortly after that edge.

So `q_sync` follows `d_async` after one to two clock periods, depending on where in the period the input changed. The output only ever changes right after a rising clock edge.

### 5.2 Setup and hold times

A flip-flop only works correctly if its D input is steady for a short time around the active clock edge.

- Setup time (`t_su`): the data must already be stable for this long before the clock edge.
- Hold time (`t_h`): the data must stay stable for this long after the clock edge.

The master latch needs `t_su` to charge its internal node to a clean logic level through the input stage, and `t_h` until its input pass gate has really closed. Together they form a window around the clock edge in which an input change is not allowed. The values come from the library data for the flip-flop cell, per process, voltage and temperature corner. For this project they are TBD.

For a signal from another clock domain, or from a pin, nothing guarantees that it stays out of this window. Sooner or later it changes inside the window. That is the situation the synchronizer is built for.

### 5.3 Metastability at the transistor level

Look at one latch inside the flip-flop: two CMOS inverters, output of each connected to the input of the other. Each inverter is a PMOS and an NMOS transistor. Its voltage transfer curve is steep in the middle: a small change at the input gives a large change at the output (gain well above 1).

![Operating points of a cross-coupled inverter pair](img/bistable_operating_points.svg)

Two inverters in a loop have three operating points, where the two curves meet:

- Node A high, node B low. Stable.
- Node A low, node B high. Stable.
- Both nodes at about the switching threshold of the inverters (roughly mid-supply). Not stable.

In the third point, both transistors of each inverter conduct, both in saturation, and the loop has positive feedback with gain above 1. A tiny difference between the two nodes (set by noise, or by how close to the clock edge the input changed) is amplified. The difference grows as `e^(t/τ)`, where `τ` is a time constant set by the node capacitance divided by the transconductance of the loop. When the difference becomes large, the latch falls into one of the two stable points.

If the input was changing just as the master latch closed, the latch can be left very near the unstable point. The time it takes to fall out depends on how close it started. It can be short, and rarely it can be long. In theory there is no upper limit. The chance that it still has not resolved after time `t` falls off as `e^(-t/τ)`.

While unresolved, the flip-flop output sits at a voltage between a clean 0 and a clean 1. The gates connected to it see an input in the forbidden zone: they conduct current from supply to ground, their outputs may be slow, may glitch, and two gates connected to the same node may decide differently (one reads 0, the other 1). That is how a single metastable node can corrupt a whole state machine.

The standard estimate for how often a synchronizer fails is:

`MTBF = e^(t_r / τ) / (T_w · f_clk · f_data)`

- `t_r` is the time the flip-flop output has to resolve before something reads it.
- `τ` and `T_w` (the effective width of the dangerous window around the clock edge) depend on the flip-flop cell and the corner. They must be taken from the library or measured (section 9). Values TBD.
- `f_clk` is the sampling clock frequency and `f_data` is the rate at which the input changes.

### 5.4 Why two flip-flops reduce the probability and do not remove it

FF1 is the flip-flop that may go metastable. It cannot be prevented, because the input can change inside its setup and hold window.

What the second flip-flop changes is `t_r`. FF1's output goes straight to FF2's D input, with no logic in between. FF2 does not read the output until one full clock period later. So the time available for FF1 to resolve is about one period minus FF1's clock-to-output delay and FF2's setup time:

`t_r ≈ T − t_cq(FF1) − t_su(FF2)`

`t_r` is in the exponent. Even a modest `t_r` that is a few `τ` larger reduces the failure rate by orders of magnitude. The values of `t_cq`, `t_su` and `τ` are TBD.

It never reaches zero, for two reasons:

- The resolution time has no upper limit. At any `t_r`, there is a finite probability that FF1 is still unresolved when FF2 samples. Then FF2 can go metastable too, and the problem moves one stage downstream. A third stage would reduce the probability further. Two stages are the common minimum.
- A synchronizer only guarantees that the output is a clean 0 or 1. It does not guarantee which one. FF1 may settle to the old value or to the new value of the input. For one bit this is harmless: the change is seen one clock earlier or one clock later. That is why it only works for single bits.

### 5.5 Why one flip-flop at half the frequency is not the same thing

A tempting alternative is one flip-flop clocked at 13 MHz (half of 26 MHz), on the idea that the slower clock gives more time. It is not equivalent to two stages feeding 26 MHz logic, for these reasons:

1. The gain is only linear. Halving `f_clk` in the formula above halves the number of dangerous clock edges per second, so the MTBF doubles. One more full period of resolution time multiplies the MTBF by `e^(T/τ)`, which is exponential and far larger when `τ` is small compared with `T`.
2. The flip-flop output is not protected. In a two-stage synchronizer, FF1's output has exactly one load, a flip-flop D input, and one full period to settle. With a single flip-flop the output feeds functional logic directly. The logic uses part of the period, and several gates and flip-flops connected to a mid-level node can disagree with each other. If the single flip-flop is made safe by giving its consumers two periods, then every consumer needs a multi-cycle path constraint. That is a separate and larger problem, and the consumers are still not isolated from a late-resolving node.
3. A 13 MHz clock has to be made. It comes from a divider flip-flop, so it is a generated clock with its own clock tree, skew and timing exceptions relative to the 26 MHz clock. The two-stage synchronizer needs no extra clock.
4. Information can be lost. A single flip-flop at 13 MHz samples every 76.92 ns. An input pulse shorter than that can fall between two samples and is never seen. Pulses of 38.46 ns can still be caught by the 26 MHz two-stage design, with some margin lost.
5. The latency is not better. The flip-flop waits for its next 13 MHz edge, up to 76.92 ns, and the 26 MHz logic then needs at least one more edge.

## 6. Boolean equations

All quantities are single bits. `rst_n` is the provisional asynchronous clear.

While `rst_n = 0` (acts at once, independent of the clock):

- `ff1 = RESET_VALUE`
- `ff2 = RESET_VALUE`

While `rst_n = 1`, at each rising edge of `clk` (value after the edge on the left, values before the edge on the right):

- `ff1_next = d_async`
- `ff2_next = ff1`

Output (a wire, no logic):

- `q_sync = ff2`

Combining the two flip-flops: the value of `d_async` that FF1 samples at clock edge `k` appears on `q_sync` after clock edge `k+1`. There is no gate on the path from `d_async` to `q_sync`.

## 7. Timing diagrams

### 7.1 Nominal synchronization latency

Let `T = 1 / 26 MHz = 38.46 ns`. An input change at a random phase is sampled by FF1 at the next rising edge, which comes between 0 and `T` after the change. FF2 samples one period after that. The output changes at the second edge, so the latency from the input change to `q_sync` is between `T` and `2T`:

| Case | Latency |
|---|---|
| Input changes just after a clock edge (worst case) | 2T = 76.92 ns |
| Input changes just before a clock edge (best case) | T = 38.46 ns |
| Nominal range | 38.46 ns to 76.92 ns |

This range excludes the clock-to-output delay of FF2 (library value, TBD) and excludes the exceptional extra delay when FF1 stays metastable longer than normal. The testbench checks the exact relation `latency = 2T − phase`, where `phase` is the time from the previous rising edge to the input change.

The latency to the logic after the synchronizer is larger. For example in the SPI slave an edge detector adds one more stage, see `architecture.md`.

### 7.2 Example: FF1 becomes metastable and resolves

![FF1 metastable for 15 ns, FF2 samples a stable value](img/sync_metastability_timing.svg)

How to read it:

- The input changes 0.46 ns before edge E1, inside the setup and hold window of FF1.
- At E1, FF1 samples a mid-level voltage and stays unresolved. In the diagram it resolves after 15 ns, to 1.
- The next edge E2 comes 38.46 ns after E1. FF1 has been steady for 23.46 ns by then, minus the setup time of FF2, so FF2 captures a clean 1.
- If FF1 had resolved to 0, FF2 would capture 0 at E2, and the 1 would be seen one clock period later at E3.

The 15 ns is a value chosen for the example. It is not a library value, and it is large compared with typical settling times. It shows that even a long resolution still fits in one period.

This diagram is drawn by hand. It cannot be reproduced by the RTL simulation (section 10).

## 8. Implementation explanation

The source is `../rtl/sync_2ff.v`. Two parts matter.

```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) ff1 <= RESET_VALUE;   // PROVISIONAL reset (D5)
    else        ff1 <= d_async;
end
```

- `always @(posedge clk or negedge rst_n)` describes a flip-flop with an asynchronous clear. The block runs on a rising clock edge, or when `rst_n` falls.
- `ff1 <= d_async` means: on the clock edge, take the value of `d_async` into `ff1`. The arrow `<=` is the non-blocking assignment. All such assignments in one clock edge use the values from before the edge.
- The same form is used for `ff2 <= ff1`. Because of the non-blocking rule, FF2 receives the old value of FF1. That is why there are two stages, and not one flip-flop with a delay: FF2 sees FF1's value from one period earlier.
- `assign q_sync = ff2` is a plain wire.

The two flip-flops are written as two separate `always` blocks so that each one maps to one flip-flop cell, and the FF1-to-FF2 connection is a wire.

## 9. Real-world ASIC constraints

### Placement and structure

- Place FF1 and FF2 next to each other, so the wire between them is as short as possible. A long wire eats into the resolution time `t_r`.
- No logic, buffer chain, or scan multiplexer between FF1.Q and FF2.D. If the flip-flops are replaced by scan flip-flops for test, the scan input multiplexer sits on the D input. Agree with the test (DFT) engineer on how the synchronizer is treated, for example by using the library's synchronizer cell or non-scan flip-flops.
- FF1's output drives only FF2, to keep its load small.
- Both flip-flops on the same clock net, with low skew between them. Skew that makes FF2's clock earlier reduces `t_r` by the same amount.
- Keep synthesis and place-and-route from merging, duplicating, retiming or resizing across the two flip-flops. Tool constraints (such as `dont_touch`) are needed. The exact commands depend on the tool flow and are TBD.
- The path from the pin to FF1's D input is asynchronous. It is excluded from normal timing checks, with an explicit constraint agreed with physical design. The path FF1 to FF2 is a normal synchronous path and is checked for setup and hold.
- Reset recovery and removal times apply to both flip-flops while the reset is asynchronous. The reset comes from `reset_sync`, so its release is synchronous to `clk`, and recovery and removal are checked by normal timing analysis.

### Standard-cell metastability characterization

The failure rate depends on `τ` and `T_w` of the actual flip-flop cell. These are physical properties of the cell design in the 130 nm process, and they change with process, supply voltage and temperature. They are usually worst at slow process, low supply and high temperature, but this must be confirmed with data.

- Ask the library vendor for `τ` and `T_w` per corner, or for the metastability data of a dedicated synchronizer cell if the library has one.
- If the data is not available, they are measured by SPICE simulation of the cell: sweep the offset between data and clock edge and measure how the clock-to-output delay grows, then fit it.
- The required MTBF target and the corner list are TBD. Without these numbers, whether two stages are enough is not known. It cannot be decided from this document.

## 10. Verification procedure and results

Run from the project root:

```
make test_sync     # compile, run, and check for ALL TESTS PASSED
make wave_sync     # same, then open sim/waveforms/sync_2ff.vcd in GTKWave
```

The testbench is `../tb/tb_sync_2ff.v`. It uses a 26 MHz clock (period 38.462 ns, half period 19.231 ns) and two instances: one with `RESET_VALUE` 0, one with 1.

| Test | What it checks | Expected | Result |
|---|---|---|---|
| 1. Reset values | Instance A gives 0 and instance B gives 1 in reset. They follow their inputs after reset release | Reset values, then input values | not run |
| 2. Different phases | The input changes at 9 phases (0.5 ns to 38.0 ns after a clock edge), once rising and once falling | Output changes exactly once, at the second clock edge, with latency `2T − phase`, always between T and 2T | not run |
| 3. Pulse widths | A 10 ns pulse between two clock edges, and a 45 ns pulse covering one edge | The short pulse is not seen. The long pulse gives one rise and one fall | not run |
| 4. Edge-only changes | Every change of `q_sync` coincides with a rising clock edge. `q_sync` equals FF1's value from one clock earlier | No violations | not run |
| 5. Asynchronous reset | Reset asserted in the middle of a period | Output goes to the reset value at once, and stays there while reset is held (PROVISIONAL behaviour) | not run |

Results: not run. The testbench was written in a workspace without a Verilog simulator, so no simulation result is claimed here. After running, replace "not run" with the result, and record the date and the version of Icarus Verilog (`iverilog -V`).

Waveform: `sim/waveforms/sync_2ff.vcd`. In GTKWave, show `clk`, `d_async`, `dut.ff1`, `q_sync`. FF1 and `q_sync` should only change right after a rising edge of `clk`, and `q_sync` should follow FF1 one period later.

### What RTL simulation cannot show

Metastability is an analog effect: the voltage of a node settles slowly, between 0 and 1, under the influence of noise. A Verilog RTL simulator has no voltages. Its flip-flop model copies either the old or the new value of the input at the clock edge, instantly. So:

- The testbench cannot create or detect real metastability. A passing test does not prove that the synchronizer is safe against it.
- The test shows that the logic of the structure is right: two stages, one edge each, the expected latency, no change between clock edges.
- Setup and hold violations are not checked in RTL simulation. They are checked in gate-level simulation with timing checks from the library, which then produce unknown (`x`) values at the output. That is a warning mechanism, not a model of metastability.
- The real robustness is established by the library characterization in section 9 (`τ`, `T_w`), by a SPICE simulation of the cell, and by the structure rules above.
- A behavioural model that randomly delays or randomizes FF1's output can be used to check that the logic after FF2 does not depend on which value FF1 settles to. That is not implemented here.

## 11. Known limitations and unresolved design decisions

- The reset strategy is confirmed (D5 closed). The RTL comments still say PROVISIONAL and are outdated.
- `τ`, `T_w`, `t_cq`, `t_su` and the MTBF target are TBD. Without them the failure rate of this synchronizer is unknown.
- The latency range excludes the clock-to-output delay and the rare extra delay from metastability.
- Single bits only. The module must never be used for a bus.
- Pulses shorter than about one clock period can be missed. For SCLK, this limits the usable SPI frequency. The limit is TBD (D1).
- The 15 ns resolution time in the timing example is only an illustration.
- The testbench has not yet been run (section 10). Gate-level simulation and SPICE characterization are not part of this phase.
