# Module 2: `edge_detect`, synchronous rising and falling edge detector

Status: RTL and testbench written. The testbench has not been run yet, because no Verilog simulator was available where it was written. Run `make test_edge` and fill in section 10.

Source file: `../rtl/edge_detect.v`
Testbench: `../tb/tb_edge_detect.v`
Diagram: `../diagrams/edge_detector.drawio`
Waveform: `../sim/waveforms/edge_detect.vcd` (created by the testbench, opens in GTKWave)

Provisional item: the reset of this module is a placeholder (section 2).

## 1. Purpose

SPI data is valid at the rising edge of SCLK. The slave must therefore act once per SCLK transition, not continuously while SCLK has a certain level. This module turns a level into events: for every 0 to 1 transition of its input it produces one pulse, exactly one internal clock period long, on `rise`, and for every 1 to 0 transition one such pulse on `fall`.

The input must already be synchronized to the internal clock, for example by `sync_2ff` (module 1). This module does not synchronize anything. Fed with an asynchronous signal, it would be unsafe (section 9).

In the SPI slave, `rise` on synchronized SCLK tells the receive logic "shift in one bit now". `fall` is available for the transmit side. The same module can be used for CS_n if the frame controller needs its edges. That decision belongs to the frame controller module.

## 2. Physical hardware structure

- One D flip-flop, FF3, on the same 26 MHz clock. It stores the value the input had one clock period earlier (`d_prev`).
- Two inverters.
- Two 2-input AND gates.

No other flip-flops. The two synchronizer flip-flops in the structural diagram belong to module 1 and are drawn only to show where this module sits.

The outputs are combinational: each is an AND gate fed by the input and by the output of FF3. They are valid shortly after a rising clock edge, and they are meant to be read by flip-flops on the same clock.

### Reset implementation

The reset strategy is now confirmed (decision D5 closed on 14.12.2026): asynchronous assertion, synchronous release, produced by `reset_sync` (`03_reset_synchronizer.md`). FF3 has an asynchronous clear that is compatible with it and is unchanged:

- Asynchronous, active-low clear `rst_n`. While `rst_n` is low, `d_prev` equals `RESET_VALUE`.
- `RESET_VALUE` is a parameter, default 0. It has to match the level of the input during reset. Section 5.5 explains why.

The comments in the RTL still say `PROVISIONAL`, which is outdated.

## 3. Structural diagram

Editable file: `../diagrams/edge_detector.drawio`. Open it at https://app.diagrams.net.

![Structure: synchronizer, delay flip-flop, AND and NOT logic](img/edge_detector_structure.svg)

The left dashed box is the synchronizer from module 1, FF1 and FF2. The right dashed box is this module: FF3 and the two AND gates. A circle at a gate input is an inversion. All three flip-flops share one clock.

## 4. Inputs and outputs

| Signal | Direction | Width | Clock domain | Active level | Description |
|---|---|---|---|---|---|
| `clk` | in | 1 | | rising edge | 26 MHz internal clock |
| `rst_n` | in | 1 | `clk` (release), asynchronous (assertion) | low | Asynchronous clear of FF3, driven by `reset_sync` |
| `d_sync` | in | 1 | `clk` | | Input. Must already be synchronized to `clk` |
| `rise` | out | 1 | `clk` | high | One clock period high for each 0 to 1 transition of `d_sync` |
| `fall` | out | 1 | `clk` | high | One clock period high for each 1 to 0 transition of `d_sync` |
| `RESET_VALUE` | parameter | 1 | | | Value of FF3 in reset. Default 0. PROVISIONAL |

`d_prev` is internal.

## 5. Operating principle

### 5.1 A level is not a transition

SPI mode 0 samples MOSI at the rising edge of SCLK. A rising edge is an instant. The level HIGH lasts for half an SCLK period. If the receive logic simply looked at the level ("shift while SCLK is HIGH"), it would shift for as long as SCLK stays HIGH, and that is many internal clock periods.

### 5.2 Example with a 2 MHz SPI clock and a 26 MHz internal clock

The 2 MHz is only an illustration. The real maximum SPI frequency is TBD (D1).

| Quantity | Value |
|---|---|
| SCLK period | 1 / 2 MHz = 500 ns |
| SCLK HIGH time (50 % duty) | 250 ns |
| Internal clock period | 1 / 26 MHz = 38.46 ns |
| Internal clock periods per SCLK period | 500 / 38.46 = 13 |
| Internal clock periods per SCLK HIGH time | 250 / 38.46 = 6.5 |

Every internal clock edge looks at the synchronized SCLK. During one HIGH interval, 6.5 clock periods long, a rule such as "shift whenever SCLK is HIGH" would find the level HIGH at 6 or at 7 clock edges, depending on the phase between the two clocks. So one SCLK pulse would shift the register six or seven times, instead of once. The received word would be filled with repeated copies of the same bit.

The edge detector replaces the level with an event. Once per SCLK period, at the transition, `rise` is high for one clock period, and the receive logic shifts once. The rest of the HIGH interval, the remaining five or six clock periods, produces no action.

The timing waveform in section 7 shows both rules side by side.

### 5.3 How the detector works

FF3 holds the input value of the previous clock period. Comparing the current value with the previous one tells what happened between the two clock edges:

- Current is 1 and previous was 0: the input rose. `rise = d_sync · !d_prev`.
- Current is 0 and previous was 1: the input fell. `fall = !d_sync · d_prev`.
- Both equal: nothing happened.

Because `d_sync` changes only just after a clock edge, `d_prev` still holds the old value for exactly one clock period after the change. During that period the comparison says "edge". At the next clock edge FF3 takes the new value, the two become equal, and the pulse ends. That is why every pulse is exactly one clock period long, independent of how long the input then stays at its new level.

### 5.4 The pulse is a clock enable, not a clock

The `rise` pulse is high for 38.46 ns. It might look like a new clock for the shift register. It is not, and it must not be used as one. It is ordinary data, an enable. The shift register keeps using `clk`. In front of each flip-flop D input there is a multiplexer that either takes the neighbour's value (shift) or keeps the flip-flop's own value (hold). The pulse is the select input:

`Q_next = rise · neighbour + !rise · Q`

Reasons for an enable and against a clock:

- One clock domain. The whole slave runs on `clk`. Static timing analysis checks every path in the normal way.
- A pulse generated by logic and used as a clock is a derived clock. It needs its own clock tree, it can glitch, it has skew against `clk`, and it needs special timing constraints and checks. Hazards in the AND gate would become false clock edges.
- With an enable, a glitch is only a wrong data value that is sampled, or not, at the next edge, and ordinary timing rules cover it.

On silicon, an enable costs one multiplexer per flip-flop. That is much less trouble than a second clock.

### 5.5 Reset behaviour

If FF3's reset value differs from the level of the input, the detector reports an edge that did not happen:

- Input held at 1 and `RESET_VALUE = 0`: `rise` is high from the moment reset is applied, until one clock period after release.
- Input held at 0 and `RESET_VALUE = 1`: the same for `fall`.

So `RESET_VALUE` has to match the value of the input during reset. In the SPI slave, FF3 and the synchronizer in front of it share the reset and the reset value, so both are cleared to the same level, and no edge is created. For SCLK in mode 0 (idle low) the value is 0. For the active-low chip select, the idle level is 1. These values are the idle levels of the pins in SPI mode 0.

If the pin is not at its reset level when reset ends, for example the controller has already pulled CS_n low, the synchronizer shows the new level two clock periods later and the detector then reports a genuine edge. Whether the frame controller should accept such a frame is not decided yet.

When reset is applied while the input is active, the flip-flops clear at slightly different moments, so the outputs can show a short glitch during assertion. Everything that reads the outputs is reset at the same time, so the glitch has no effect.

## 6. Boolean equations

Combinational outputs:

- `rise = d_sync · !d_prev`
- `fall = !d_sync · d_prev`

Flip-flop (value after the rising clock edge):

- `d_prev_next = d_sync`

While the provisional reset is active: `d_prev = RESET_VALUE`.

### Truth table

`d_sync` is the current input, `d_prev` is the input one clock period earlier. Two inputs give four rows, so this is the complete table.

| `d_sync` | `d_prev` | `rise` | `fall` | Meaning |
|---|---|---|---|---|
| 0 | 0 | 0 | 0 | Steady LOW |
| 0 | 1 | 0 | 1 | Falling edge: it was 1, now 0 |
| 1 | 0 | 1 | 0 | Rising edge: it was 0, now 1 |
| 1 | 1 | 0 | 0 | Steady HIGH |

`rise` and `fall` are never 1 together.

## 7. Timing diagrams

![Timing: synchronized SCLK, delayed SCLK, rise pulse, fall pulse](img/edge_detect_timing.svg)

How to read it, with SCLK at 2 MHz (13 clock periods per SCLK period, here 6 HIGH and 7 LOW) and the internal clock at 26 MHz:

- `sclk_sync` is the synchronized SCLK. It changes just after rising clock edges 2, 8 and 15.
- `sclk_sync_d` is `d_prev`: the same signal, one clock period later.
- `rise` is high between the moment `sclk_sync` rises and the moment `sclk_sync_d` follows: exactly one clock period. It is the only period in which `sclk_sync` is 1 and `sclk_sync_d` is still 0.
- `fall` is the same for the falling transition.
- A receiver using `rise` as an enable acts once, at clock edge 3 and again at edge 16. A receiver looking at the level acts at edges 3 to 8 and again from edge 16: six times for the first HIGH interval.

### Delay

The detector adds one clock period of delay between the change of `d_sync` and the action of the receiver:

| Step | Time after the SCLK edge at the pin |
|---|---|
| `sclk_sync` changes (module 1) | 1 to 2 clock periods: 38.46 to 76.92 ns |
| `rise` is high for one clock period | until 2 to 3 clock periods: 76.92 to 115.38 ns |
| Flip-flops that use `rise` as an enable take their new value | at the end of that period: 76.92 to 115.38 ns |

The shift happens 2 to 3 clock periods after the SCLK edge at the pin, which is 76.92 to 115.38 ns at 26 MHz. These figures do not include the clock-to-output delay of the flip-flops, nor the rare extra delay when a synchronizer flip-flop is metastable. The testbench checks the exact start time of every pulse against the input change.

For a 2 MHz SCLK this delay (up to 115.38 ns) is less than a quarter of the SCLK period (500 ns), so the data on MOSI is still valid when the bit is shifted. Both SCLK and MOSI take the same synchronizer path, so they stay aligned. The relation at higher SCLK frequencies is the subject of D1.

## 8. Implementation explanation

The source is `../rtl/edge_detect.v`.

```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) d_prev <= RESET_VALUE;   // PROVISIONAL reset (D5)
    else        d_prev <= d_sync;
end

assign rise =  d_sync & ~d_prev;
assign fall = ~d_sync &  d_prev;
```

- The `always` block describes FF3. At each rising clock edge it takes a copy of `d_sync`. The assignment `<=` uses the value of `d_sync` from before the edge. That is the "previous" value.
- `assign` describes combinational logic. `&` is AND and `~` is NOT, the same as `·` and `!` in the equations. There is no clock in these two lines: the outputs follow their inputs at once, with the gate delay.
- Because all flip-flop outputs change only after a clock edge, `rise` and `fall` also change only after clock edges.

## 9. Real-world ASIC constraints

- The input must be synchronous. If an asynchronous signal were connected to `d_sync`, the AND gates and FF3 could see different values of it, because they sample at different instants. That produces false pulses, or pulses of the wrong width, or none. Metastability in FF3 would additionally reach the gates. Always put the synchronizer first.
- The outputs are combinational. When the input and FF3 change at the same edge, a real gate can produce a short glitch. For this circuit, in the normal operation described above, the two inputs of each AND gate never change in opposite directions that could produce a one-glitch, but this is not guaranteed under all conditions, such as reset assertion. The glitch is harmless as long as the outputs are read only by flip-flops on the same clock, because the glitch has settled before the next edge. Never use `rise` or `fall` as a clock, as an asynchronous set or reset, or as a latch enable.
- Timing. The path from FF2 or FF3, through the AND gate, to the consumer flip-flops is an ordinary one-cycle path. It is checked by static timing analysis. Its budget is one period minus clock-to-output, gate delay, wiring and setup time. The numbers are TBD (library).
- Fan-out. `rise` will drive the select input of the shift register multiplexers and the counter, a few dozen loads. A buffer tree is likely. That adds delay to the path above. The alternative, registering the outputs, would remove the combinational timing issue and add one more clock period of delay. It is not implemented. It is a decision for later.
- Placement. FF3 should be placed close to FF2 and to the two AND gates. The clock skew between FF2, FF3 and the consumers should be small.
- Reset. The same reset must reach FF3 and the synchronizer in front of it, with the same reset values (section 5.5).
- No clock gating and no derived clocks are used. The enable approach was chosen on purpose (section 5.4).

## 10. Verification procedure and results

Run from the project root:

```
make test_edge     # compile, run, check for ALL TESTS PASSED
make wave_edge     # same, then open sim/waveforms/edge_detect.vcd in GTKWave
```

The testbench is `../tb/tb_edge_detect.v`. It runs four instances at the same time:

- A: `edge_detect`, `RESET_VALUE` 0, input driven in step with the clock.
- B: `edge_detect`, `RESET_VALUE` 1, input held at 1 (like an idle-high chip select).
- C: `edge_detect`, `RESET_VALUE` 0, input held at 1. This is the deliberate mismatch of section 5.5.
- Chain: `sync_2ff` followed by `edge_detect`, with an asynchronous input (like SCLK).

| Test | What it checks | Expected | Result |
|---|---|---|---|
| 1. Reset | No pulses in reset for A, B and the chain. C shows the mismatch | A, B, chain: 0. C: `rise` high | not run |
| 2. After reset | No pulses at reset release | A, B, chain: no pulse. C: ends one period after release | not run |
| 3. Sustained LOW | 20 clock periods of input 0 | No pulse | not run |
| 4. Rising transition | One 0 to 1 transition, then 20 periods of sustained HIGH | Exactly one `rise` pulse, one period wide, no `fall` | not run |
| 5. Falling transition | One 1 to 0 transition, then 20 periods of sustained LOW | Exactly one `fall` pulse, one period wide, no `rise` | not run |
| 6. One-period pulse | Input high for one clock period | One `rise` pulse, directly followed by one `fall` pulse | not run |
| 7. Toggling | Input toggles every clock period | 5 `rise` and 5 `fall` pulses | not run |
| 8. Random | 400 random clock periods, pulse counts against a model in the testbench. Every clock period: outputs equal the equations. `rise` and `fall` never together. Every pulse one period wide | All equal | not run |
| 9. Chain, phases | The asynchronous input changes at 9 phases (0.5 to 38.0 ns after a clock edge), rising and falling | Exactly one pulse, starting at the second clock edge after the change, one period wide | not run |
| 10. Chain, pulse widths | A 10 ns input pulse between two edges. A 45 ns input pulse over one edge | No pulse for the 10 ns pulse. For the 45 ns pulse one `rise`, then one `fall` one period later | not run |
| 11. Chain, reset | Reset asserted mid-period while the input is HIGH, then released | Outputs cleared, no pulse in reset. After release one `rise` pulse, because the pin is really HIGH | not run |

Results: not run. The testbench was written in a workspace without a Verilog simulator, so no result is claimed. After running, replace "not run" with the result, and record the date and the Icarus Verilog version (`iverilog -V`).

Waveform: `sim/waveforms/edge_detect.vcd`. In GTKWave, add for instance A: `clk`, `d_a`, `dut_a.d_prev`, `rise_a`, `fall_a`. For the chain: `sclk_async`, `u_sync.ff1`, `sclk_s`, `u_ed.d_prev`, `rise_s`, `fall_s`.

### Missed pulses and synchronization delays

- The detector itself misses nothing. It compares every pair of consecutive clock samples, so every change of `d_sync` gives one pulse. Test 8 checks this against a model.
- Missed events happen earlier, in the synchronizer. The synchronizer samples the pin only at clock edges. An input pulse that falls between two edges is not seen (test 10). Pulses shorter than about one clock period can be lost, and pulses of one to two clock periods can arrive with a width that is stretched or shrunk by up to one period.
- Two transitions of the input less than one clock period apart can merge into one, or disappear.
- A short sampled pulse gives a `rise` pulse followed immediately by a `fall` pulse (tests 6 and 10). The receive logic must accept this.
- The delay from the pin to the action is 2 to 3 clock periods (section 7). For SPI this limits the SCLK frequency, because the delay must stay small against the SCLK period, and because SCLK phases must not be shorter than about two clock periods. The limit is TBD (D1).

### What RTL simulation cannot show

- The RTL simulator is zero-delay. It does not show gate delays, real glitches or hazards on the AND-gate outputs, nor metastability in the synchronizer. See `01_synchronizer.md`, section 10.
- A passing test shows that the logic is right and that the pulses have the right count, position and width in an ideal circuit. The physical points of section 9 need timing analysis of the real netlist.

## 11. Known limitations and unresolved design decisions

- The reset strategy is confirmed (D5 closed). `RESET_VALUE` must match the level of the input during reset (section 5.5).
- Whether a frame that is already in progress at reset release should be accepted is not decided.
- The outputs are combinational and not registered. Registered outputs would remove the combinational timing issue at the cost of one clock period of delay. That decision is open.
- The delay figures exclude the clock-to-output delay and metastability delay. They are TBD for the library.
- The maximum SCLK frequency follows from the synchronizer and this delay. It is TBD (D1).
- The testbench has not yet been run. Gate-level timing and glitch analysis are not part of this phase.
