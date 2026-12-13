// =============================================================================
// sync_2ff : two-stage single-bit synchronizer
//
// Brings ONE asynchronous bit into the clk domain.
//
//   d_async --> [FF1] --> [FF2] --> q_sync
//                 ^         ^
//                 +--- clk --+
//
// Hardware: two rising-edge-triggered D flip-flops in series, same clock.
//           FF1 samples the asynchronous input.
//           FF2 samples FF1.
//           NO logic between FF1.Q and FF2.D.
//           Only FF2 (q_sync) may be used by functional logic.
//           ff1 must never be used anywhere else.
//
// Use for single bits only. Never synchronize a multi-bit bus with several
// copies of this module: the bits can be captured at different clock edges.
//
// Nominal latency d_async -> q_sync: between 1 and 2 clock periods
// (38.46 ns to 76.92 ns at 26 MHz), excluding exceptional metastability delay.
//
// -----------------------------------------------------------------------------
// PROVISIONAL RESET (open decision D5, see docs/open_decisions.md)
//   The reset strategy of the project is NOT confirmed. This module uses an
//   asynchronous, active-low clear of both flip-flops to RESET_VALUE.
//   This is a placeholder so that simulation starts from a known state.
//   It may be changed when D5 is decided (for example to a reset taken from
//   a reset synchronizer, or to no reset at all). Do not treat it as a
//   specification.
//
// RESET_VALUE: value of the output while in reset.
//   0 for SCLK and MOSI, 1 for the active-low chip select (idle level).
// -----------------------------------------------------------------------------
// Synthesis note: tools must not merge, duplicate, retime or put logic between
// ff1 and ff2. See docs/01_synchronizer.md, section 9.
// =============================================================================

`timescale 1ns/1ps

module sync_2ff #(
    parameter RESET_VALUE = 1'b0
) (
    input  wire clk,       // internal clock, 26 MHz
    input  wire rst_n,     // PROVISIONAL asynchronous reset, active low (D5)
    input  wire d_async,   // asynchronous input bit
    output wire q_sync     // synchronized output (FF2)
);

    reg ff1;               // stage 1: samples the asynchronous input
    reg ff2;               // stage 2: samples ff1, drives q_sync

    // Stage 1. May become metastable. Its output is used by ff2 only.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            ff1 <= RESET_VALUE;       // PROVISIONAL reset (D5)
        else
            ff1 <= d_async;
    end

    // Stage 2. Direct connection from ff1: no logic in between.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            ff2 <= RESET_VALUE;       // PROVISIONAL reset (D5)
        else
            ff2 <= ff1;
    end

    assign q_sync = ff2;

endmodule
