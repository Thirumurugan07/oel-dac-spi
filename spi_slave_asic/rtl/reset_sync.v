// =============================================================================
// reset_sync : reset synchronizer, asynchronous assertion, synchronous release
//
// Turns the asynchronous power-on-reset pin por_n into the internal reset
// rst_n that every other module of the SPI slave uses.
//
//              +-----+    +-----+
//   1'b1 ----->| D  Q|--->| D  Q|---> rst_n
//              |  FF1|    |  FF2|
//   clk ------>|>    |    |>    |
//   por_n ---->| RN  |    | RN  |       (RN = asynchronous clear, active low)
//              +-----+    +-----+
//
// Behaviour
//   Assertion  : por_n going low clears FF1 and FF2 at once. rst_n goes low
//                without waiting for a clock edge. The clock may even be
//                stopped.
//   Release    : por_n going high does nothing by itself. The constant 1 is
//                shifted through FF1 and FF2 by the clock. rst_n goes high
//                at the second rising clock edge after por_n went high,
//                that is 1 to 2 clock periods after por_n (38.46 to 76.92 ns
//                at 26 MHz), and always right after a clock edge.
//                So the release is synchronous to clk. Every flip-flop that
//                uses rst_n sees the release as an ordinary clocked signal,
//                and the recovery and removal times of its clear input can be
//                checked by normal static timing analysis.
//   Short por_n pulses are stretched: rst_n stays low for at least one clock
//                period after por_n returns high.
//
// Polarity and names (confirmed by the supervisor, see docs/open_decisions.md)
//   por_n : asynchronous power-on reset, active low, from outside the block
//   clk   : the 26 MHz reference clock (called ref_clk at chip level)
//   rst_n : internal reset, active low, asynchronous assertion, synchronous
//           release. Use this, never por_n, as the reset of all other modules.
//
// Synthesis note
//   FF1 and FF2 are asynchronous-clear flip-flops. FF1.D is tied to 1.
//   As in sync_2ff, no logic may be placed between FF1.Q and FF2.D, and the
//   two flip-flops must not be merged or retimed. por_n has no synchronizer
//   in front: it is allowed to change at any time, that is the point of the
//   circuit. FF1 can become metastable only when por_n rises close to a clock
//   edge (recovery violation). FF2 gives it one clock period to resolve, as
//   in a normal 2-flip-flop synchronizer.
//
// Simulation note
//   The always blocks wake up on a falling edge of por_n or on a rising clock
//   edge. If por_n starts at 0 at time 0 there is no falling edge, and the
//   clear only happens at the first rising clock edge. A testbench should
//   start with por_n = 1 and then drive it to 0. Real hardware has no such
//   problem.
// =============================================================================

`timescale 1ns/1ps

module reset_sync (
    input  wire clk,       // 26 MHz reference clock
    input  wire por_n,     // asynchronous power-on reset, active low
    output wire rst_n      // internal reset: async assertion, sync release
);

    reg ff1;               // stage 1: shifts in the constant 1
    reg ff2;               // stage 2: drives rst_n

    // Stage 1. Cleared asynchronously. May go metastable if por_n rises right
    // before a clock edge; ff2 gives it one period to resolve.
    always @(posedge clk or negedge por_n) begin
        if (!por_n)
            ff1 <= 1'b0;
        else
            ff1 <= 1'b1;
    end

    // Stage 2. Direct connection from ff1: no logic in between.
    always @(posedge clk or negedge por_n) begin
        if (!por_n)
            ff2 <= 1'b0;
        else
            ff2 <= ff1;
    end

    assign rst_n = ff2;

endmodule
