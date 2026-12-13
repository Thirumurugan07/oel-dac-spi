// =============================================================================
// edge_detect : synchronous rising and falling edge detector
//
// The input d_sync MUST already be synchronized to clk (for example the output
// of sync_2ff). This module does not synchronize anything.
//
//              +-------+
//   d_sync --+-->D   Q +--- d_prev (the value of d_sync one clock earlier)
//            |  | FF3  |
//            |  +--^---+
//            |     |
//            |    clk
//            |
//            +--> rise = d_sync .  !d_prev     (0 -> 1 transition)
//            +--> fall = !d_sync . d_prev      (1 -> 0 transition)
//
// Hardware: one D flip-flop (d_prev), two inverters, two 2-input AND gates.
//
// Each output is high for exactly one clk period for each transition of d_sync.
// The outputs are combinational functions of two flip-flop outputs. They are
// valid shortly after a rising clk edge and must be used by synchronous logic
// of the same clk (as a clock ENABLE), never as a clock.
//
// Because d_sync changes only just after a clk edge, a pulse starts right after
// the edge at which d_sync changed and ends right after the next edge.
//
// -----------------------------------------------------------------------------
// PROVISIONAL RESET (open decision D5, see docs/open_decisions.md)
//   d_prev has an asynchronous active-low clear to RESET_VALUE. This is a
//   placeholder, not a specification, and may change when D5 is decided.
//   RESET_VALUE must equal the value of d_sync during reset (normally the reset
//   value of the sync_2ff in front of it). If it does not, the outputs show an
//   unintended edge during reset and at reset release. See docs/02_edge_detection.md.
// -----------------------------------------------------------------------------
// =============================================================================

`timescale 1ns/1ps

module edge_detect #(
    parameter RESET_VALUE = 1'b0
) (
    input  wire clk,       // internal clock, 26 MHz
    input  wire rst_n,     // PROVISIONAL asynchronous reset, active low (D5)
    input  wire d_sync,    // input, already synchronized to clk
    output wire rise,      // one clk period high on every 0 -> 1 transition
    output wire fall       // one clk period high on every 1 -> 0 transition
);

    reg d_prev;            // d_sync delayed by one clock period

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            d_prev <= RESET_VALUE;    // PROVISIONAL reset (D5)
        else
            d_prev <= d_sync;
    end

    assign rise =  d_sync & ~d_prev;
    assign fall = ~d_sync &  d_prev;

endmodule
