# Module template: `<module_name>`

Copy this file to `docs/modules/<module_name>.md` and fill in all eleven sections. Write for an analog or mixed-signal engineer who knows circuits but not Verilog. If a section does not apply yet, write "Not applicable yet" and the reason. Never delete a section. Mark anything unconfirmed as TBD and add it to `docs/open_decisions.md`.

Status: draft / implemented / verified
Source file: `rtl/<module_name>.v`
Testbench: `tb/<module_name>_tb.v`
Diagram: `diagrams/<module_name>.drawio`

## 1. Purpose

One or two sentences. What problem does this module solve in the SPI slave, and what would break without it?

## 2. Physical hardware structure

What exists on the chip: how many flip-flops, which gates, which clock and reset each flip-flop uses. Give counts. Explain in circuit terms (an edge-triggered storage element with a data input D and output Q, a multiplexer, an AND gate), not in code terms.

## 3. Structural diagram

Editable file: `diagrams/<module_name>.drawio`. Also an exported image in `docs/img/` if the document shows it.

## 4. Inputs and outputs

| Signal | Direction | Width | Clock domain | Active level | Description |
|---|---|---|---|---|---|

## 5. Operating principle

How the module behaves, step by step, in words. Start from the situation before the first event, then what happens at each clock edge.

## 6. Boolean equations

One equation per output or internal node. `·` is AND, `+` is OR, `!A` is NOT A. For registers, write the next-state equation and say that it is sampled at the rising clock edge.

## 7. Timing diagrams

Show the pins and internal nodes over time, with the clock edges marked. Say which values are assumed. Store the file in `docs/img/` and name it `<module_name>_timing.<ext>`.

## 8. Implementation explanation

How the Verilog realizes sections 2 to 6. Point to line ranges or code blocks. Explain every construct that an analog engineer might not know (non-blocking assignment, `always` block, `case`).

## 9. Real-world ASIC constraints

What matters on silicon for this module: metastability, setup and hold margins, reset recovery and removal, clock-to-output delay, fan-out, placement of related flip-flops, pad behaviour, test (scan) considerations. Separate general constraints from numbers that are confirmed for this project. Numbers that are not confirmed are TBD.

## 10. Verification procedure and results

| Test | What it checks | Expected | Result |
|---|---|---|---|

State the command that runs the tests, the date, and the tool versions. Results table stays empty until the tests have actually run. Link the waveform file.

## 11. Known limitations and unresolved design decisions

Bullet list. Each item either links to an ID in `docs/open_decisions.md` or states why it is a known limitation of this module.
