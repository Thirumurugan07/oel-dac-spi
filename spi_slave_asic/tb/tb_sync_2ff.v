// =============================================================================
// Testbench for sync_2ff
//
// Run from the project root:  make sim_sync
// Waveform:                   sim/waveforms/sync_2ff.vcd
//
// What this testbench can and cannot show
//   It checks the LOGICAL behaviour: latency, edge-only changes, reset.
//   It cannot reproduce physical metastability. In RTL simulation a flip-flop
//   always takes either the old or the new value, instantly. Real metastability
//   is an analog effect (see docs/01_synchronizer.md, section 5).
// =============================================================================

`timescale 1ns/1ps

module tb_sync_2ff;

    // ---- 26 MHz clock: period 38.462 ns (26.0 MHz to 3 digits) --------------
    localparam real T    = 38.462;
    localparam real HALF = 19.231;

    reg  clk;
    reg  rst_n;
    reg  d_async;
    wire q_sync;

    reg  d_async_b;
    wire q_sync_b;

    // Instance A: RESET_VALUE = 0 (as for SCLK and MOSI)
    sync_2ff #(.RESET_VALUE(1'b0)) dut (
        .clk(clk), .rst_n(rst_n), .d_async(d_async), .q_sync(q_sync)
    );

    // Instance B: RESET_VALUE = 1 (as for the active-low chip select)
    sync_2ff #(.RESET_VALUE(1'b1)) dut_b (
        .clk(clk), .rst_n(rst_n), .d_async(d_async_b), .q_sync(q_sync_b)
    );

    initial clk = 1'b0;
    always #(HALF) clk = ~clk;

    // ---- bookkeeping ----------------------------------------------------------
    integer checks;
    integer errors;
    integer q_change_count;
    integer off_edge_changes;
    integer ff1_mismatches;
    reg     monitor_en;
    real    last_posedge;
    real    t_q_change;
    reg     ff1_prev;

    // test parameters passed to the phase test task
    real    phase_ns;
    reg     new_val;

    real    phases [0:8];
    integer i;
    integer cnt0;

    initial begin
        checks           = 0;
        errors           = 0;
        q_change_count   = 0;
        off_edge_changes = 0;
        ff1_mismatches   = 0;
        monitor_en       = 1'b0;
        last_posedge     = 0.0;
        t_q_change       = 0.0;
        ff1_prev         = 1'b0;
    end

    // time of every rising clock edge
    always @(posedge clk) last_posedge = $realtime;

    // every change of the synchronized output: count it, remember when it
    // happened, and check that it happened on a rising clock edge
    always @(q_sync) begin
        q_change_count = q_change_count + 1;
        t_q_change     = $realtime;
        if (monitor_en) begin
            if (($realtime - last_posedge) > 0.005)
                off_edge_changes = off_edge_changes + 1;
        end
    end

    // q_sync must always equal the value FF1 had at the previous rising edge
    always @(posedge clk) ff1_prev <= dut.ff1;
    always @(negedge clk) begin
        if (monitor_en) begin
            if (q_sync !== ff1_prev)
                ff1_mismatches = ff1_mismatches + 1;
        end
    end

    // ---- helper task ----------------------------------------------------------
    task check;
        input          cond;
        input [511:0]  name;      // up to 64 characters
        begin
            checks = checks + 1;
            if (cond) begin
                $display("PASS: %0s", name);
            end else begin
                errors = errors + 1;
                $display("FAIL: %0s", name);
            end
        end
    endtask

    // Change d_async phase_ns after a rising clock edge to new_val and verify
    // that q_sync follows exactly at the second rising edge after the change.
    task phase_test;
        real t_in;
        real exp_lat;
        real lat;
        begin
            @(posedge clk);
            #(phase_ns);
            t_in    = $realtime;
            cnt0    = q_change_count;
            d_async = new_val;
            #(3.0 * T);
            exp_lat = 2.0 * T - phase_ns;
            lat     = t_q_change - t_in;
            $display("  phase %6.2f ns, new value %0d: latency %7.3f ns (expected %7.3f ns)",
                     phase_ns, new_val, lat, exp_lat);
            check(q_sync === new_val,                       "output holds the new value");
            check(q_change_count == cnt0 + 1,               "exactly one output change");
            check((lat > T - 0.005) && (lat < 2.0 * T + 0.005),
                                                            "latency between 1 and 2 periods");
            check(((lat - exp_lat) < 0.005) && ((exp_lat - lat) < 0.005),
                                                            "latency equals 2 periods minus phase");
        end
    endtask

    // ---- test sequence ----------------------------------------------------------
    initial begin
        $dumpfile("sim/waveforms/sync_2ff.vcd");
        $dumpvars(0, tb_sync_2ff);

        phases[0] = 0.5;
        phases[1] = 3.0;
        phases[2] = 8.0;
        phases[3] = 12.5;
        phases[4] = 19.0;
        phases[5] = 25.0;
        phases[6] = 31.0;
        phases[7] = 36.0;
        phases[8] = 38.0;

        rst_n     = 1'b0;
        d_async   = 1'b0;
        d_async_b = 1'b0;

        // ---- Test 1: reset values -----------------------------------------------
        $display("--- Test 1: reset values (PROVISIONAL reset, open decision D5) ---");
        #(3.0 * T + 3.0);
        check(q_sync   === 1'b0, "instance A output is 0 in reset");
        check(q_sync_b === 1'b1, "instance B output is 1 in reset");

        // release reset 10 ns after a rising edge
        @(posedge clk);
        #10.0;
        rst_n = 1'b1;
        #(4.0 * T);
        check(q_sync   === 1'b0, "instance A stays 0 after reset release (input 0)");
        check(q_sync_b === 1'b0, "instance B follows its input 0 within 2 periods");

        // ---- Test 2: asynchronous transitions at different clock phases -----------
        $display("--- Test 2: input changes at 9 different phases, rising and falling ---");
        monitor_en = 1'b1;
        for (i = 0; i < 9; i = i + 1) begin
            phase_ns = phases[i];
            new_val  = 1'b1;
            phase_test;
            new_val  = 1'b0;
            phase_test;
        end

        // ---- Test 3: pulses narrower and wider than one clock period ---------------
        $display("--- Test 3: short and long pulses ---");
        // 10 ns pulse placed between two rising edges: never sampled
        @(posedge clk);
        #5.0;
        cnt0 = q_change_count;
        d_async = 1'b1;
        #10.0;
        d_async = 1'b0;
        #(4.0 * T);
        check(q_change_count == cnt0, "10 ns pulse between two edges is not seen");

        // 45 ns pulse covers one rising edge: seen as exactly one clock period high
        @(posedge clk);
        #5.0;
        cnt0 = q_change_count;
        d_async = 1'b1;
        #45.0;
        d_async = 1'b0;
        #(5.0 * T);
        check(q_change_count == cnt0 + 2, "45 ns pulse gives one rise and one fall");
        check(q_sync === 1'b0,            "output back to 0 after the long pulse");

        // ---- Test 4: edge-only changes over the whole run ---------------------------
        $display("--- Test 4: second stage changes only on the rising clock edge ---");
        check(off_edge_changes == 0, "no output change away from a rising clock edge");
        check(ff1_mismatches   == 0, "output always equals FF1 one clock earlier");

        // ---- Test 5: asynchronous reset in the middle of a clock period -------------
        // PROVISIONAL behaviour (D5): the clear is asynchronous.
        $display("--- Test 5: asynchronous reset assertion (PROVISIONAL, D5) ---");
        monitor_en = 1'b0;
        d_async = 1'b1;
        #(4.0 * T);
        check(q_sync === 1'b1, "output is 1 before reset assertion");
        @(posedge clk);
        #7.0;
        rst_n = 1'b0;
        #1.0;
        check(q_sync   === 1'b0, "instance A clears at once, between clock edges");
        check(q_sync_b === 1'b1, "instance B goes to 1 at once, between clock edges");
        #(2.0 * T);
        check(q_sync === 1'b0, "output stays at the reset value while reset is held");
        d_async = 1'b0;
        @(posedge clk);
        #10.0;
        rst_n = 1'b1;
        #(4.0 * T);
        check(q_sync === 1'b0, "output 0 after release, input is 0");

        // ---- summary --------------------------------------------------------------
        $display("----------------------------------------------");
        if (errors == 0)
            $display("ALL TESTS PASSED (%0d checks)", checks);
        else
            $display("FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end

    // watchdog
    initial begin
        #200000.0;
        $display("FAILED: timeout");
        $finish;
    end

endmodule
