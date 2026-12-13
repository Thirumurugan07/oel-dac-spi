// =============================================================================
// Testbench for edge_detect (and for sync_2ff + edge_detect together)
//
// Run from the project root:  make sim_edge
// Waveform:                   sim/waveforms/edge_detect.vcd
//
// Instances
//   A     edge_detect, RESET_VALUE 0, input driven in step with clk
//   B     edge_detect, RESET_VALUE 1, input idles at 1 (like an active-low CS)
//   C     edge_detect, RESET_VALUE 0, input held at 1: deliberate mismatch
//   chain sync_2ff followed by edge_detect, input asynchronous (like SCLK)
//
// RTL simulation cannot show metastability. See docs/02_edge_detection.md.
// =============================================================================

`timescale 1ns/1ps

module tb_edge_detect;

    localparam real T    = 38.462;     // 26 MHz
    localparam real HALF = 19.231;

    reg clk;
    reg rst_n;

    reg  d_a, d_b, d_c;
    wire rise_a, fall_a, rise_b, fall_b, rise_c, fall_c;

    reg  sclk_async;
    wire sclk_s, rise_s, fall_s;

    edge_detect #(.RESET_VALUE(1'b0)) dut_a (
        .clk(clk), .rst_n(rst_n), .d_sync(d_a), .rise(rise_a), .fall(fall_a));
    edge_detect #(.RESET_VALUE(1'b1)) dut_b (
        .clk(clk), .rst_n(rst_n), .d_sync(d_b), .rise(rise_b), .fall(fall_b));
    edge_detect #(.RESET_VALUE(1'b0)) dut_c (
        .clk(clk), .rst_n(rst_n), .d_sync(d_c), .rise(rise_c), .fall(fall_c));

    sync_2ff    #(.RESET_VALUE(1'b0)) u_sync (
        .clk(clk), .rst_n(rst_n), .d_async(sclk_async), .q_sync(sclk_s));
    edge_detect #(.RESET_VALUE(1'b0)) u_ed (
        .clk(clk), .rst_n(rst_n), .d_sync(sclk_s), .rise(rise_s), .fall(fall_s));

    initial clk = 1'b0;
    always #(HALF) clk = ~clk;

    // ---- bookkeeping ----------------------------------------------------------
    integer checks, errors;
    reg     cnt_en;            // enables pulse counting (after the first reset)
    reg     mon_a;             // enables the cycle-by-cycle check of instance A

    integer rise_a_cnt, fall_a_cnt, rise_b_cnt, fall_b_cnt;
    integer rise_s_cnt, fall_s_cnt;
    integer a_mismatch, a_both, s_both;

    real    t_ra, w_ra;        // instance A: start time and width of last rise pulse
    real    t_fa, w_fa;
    real    t_rs, w_rs;        // chain: start time and width of last rise pulse
    real    t_fs, w_fs;
    integer width_err;

    reg     prev_a;            // testbench model of d_prev for instance A

    initial begin
        checks = 0; errors = 0; cnt_en = 1'b0; mon_a = 1'b0;
        rise_a_cnt = 0; fall_a_cnt = 0; rise_b_cnt = 0; fall_b_cnt = 0;
        rise_s_cnt = 0; fall_s_cnt = 0;
        a_mismatch = 0; a_both = 0; s_both = 0; width_err = 0;
        t_ra = 0.0; w_ra = 0.0; t_fa = 0.0; w_fa = 0.0;
        t_rs = 0.0; w_rs = 0.0; t_fs = 0.0; w_fs = 0.0;
        prev_a = 1'b0;
    end

    // pulse counters and pulse widths
    always @(posedge rise_a) begin if (cnt_en) rise_a_cnt = rise_a_cnt + 1; t_ra = $realtime; end
    always @(negedge rise_a) begin
        if (cnt_en) begin
            w_ra = $realtime - t_ra;
            if ((w_ra > T + 0.01) || (w_ra < T - 0.01)) width_err = width_err + 1;
        end
    end
    always @(posedge fall_a) begin if (cnt_en) fall_a_cnt = fall_a_cnt + 1; t_fa = $realtime; end
    always @(negedge fall_a) begin
        if (cnt_en) begin
            w_fa = $realtime - t_fa;
            if ((w_fa > T + 0.01) || (w_fa < T - 0.01)) width_err = width_err + 1;
        end
    end
    always @(posedge rise_b) begin if (cnt_en) rise_b_cnt = rise_b_cnt + 1; end
    always @(posedge fall_b) begin if (cnt_en) fall_b_cnt = fall_b_cnt + 1; end

    always @(posedge rise_s) begin if (cnt_en) rise_s_cnt = rise_s_cnt + 1; t_rs = $realtime; end
    always @(negedge rise_s) begin if (cnt_en) w_rs = $realtime - t_rs; end
    always @(posedge fall_s) begin if (cnt_en) fall_s_cnt = fall_s_cnt + 1; t_fs = $realtime; end
    always @(negedge fall_s) begin if (cnt_en) w_fs = $realtime - t_fs; end

    // model of d_prev for instance A, and cycle-by-cycle comparison at mid-cycle
    always @(posedge clk) prev_a <= d_a;
    always @(negedge clk) begin
        if (mon_a) begin
            if (rise_a !== (d_a & ~prev_a)) a_mismatch = a_mismatch + 1;
            if (fall_a !== (~d_a & prev_a)) a_mismatch = a_mismatch + 1;
            if (rise_a & fall_a)            a_both = a_both + 1;
        end
        if (cnt_en) begin
            if (rise_s & fall_s) s_both = s_both + 1;
        end
    end

    // ---- helper tasks -----------------------------------------------------------
    task check;
        input          cond;
        input [511:0]  name;      // up to 64 characters
        begin
            checks = checks + 1;
            if (cond) $display("PASS: %0s", name);
            else begin errors = errors + 1; $display("FAIL: %0s", name); end
        end
    endtask

    // drive instance A with one new value per clock period
    task drive;
        input v;
        begin
            @(posedge clk);
            d_a <= v;
        end
    endtask

    // ---- variables for the tests ---------------------------------------------------
    integer i, k, cnt_r0, cnt_f0, exp_r, exp_f;
    integer seed;
    integer cnt_a_r, cnt_a_f;
    integer rnd;
    reg     vv, mprev;
    real    phases [0:8];
    real    phase_ns, t_in, exp_start, t_end;
    reg     new_val;

    // Toggle the asynchronous input phase_ns after a rising edge, check the pulse
    task chain_phase_test;
        begin
            @(posedge clk);
            #(phase_ns);
            t_in       = $realtime;
            cnt_r0     = rise_s_cnt;
            cnt_f0     = fall_s_cnt;
            sclk_async = new_val;
            #(5.0 * T);
            exp_start = t_in + 2.0 * T - phase_ns;
            $display("  phase %6.2f ns, new value %0d: pulse starts %7.3f ns after the change (expected %7.3f)",
                     phase_ns, new_val, (new_val ? t_rs : t_fs) - t_in, exp_start - t_in);
            if (new_val) begin
                check(rise_s_cnt == cnt_r0 + 1,  "exactly one rise pulse");
                check(fall_s_cnt == cnt_f0,      "no fall pulse");
                check(((t_rs - exp_start) < 0.01) && ((exp_start - t_rs) < 0.01),
                                                 "rise pulse at the second clock edge");
                check(((w_rs - T) < 0.01) && ((T - w_rs) < 0.01), "rise pulse one period wide");
            end else begin
                check(fall_s_cnt == cnt_f0 + 1,  "exactly one fall pulse");
                check(rise_s_cnt == cnt_r0,      "no rise pulse");
                check(((t_fs - exp_start) < 0.01) && ((exp_start - t_fs) < 0.01),
                                                 "fall pulse at the second clock edge");
                check(((w_fs - T) < 0.01) && ((T - w_fs) < 0.01), "fall pulse one period wide");
            end
        end
    endtask

    // ---- test sequence ------------------------------------------------------------------
    initial begin
        $dumpfile("sim/waveforms/edge_detect.vcd");
        $dumpvars(0, tb_edge_detect);

        phases[0] = 0.5;  phases[1] = 3.0;  phases[2] = 8.0;
        phases[3] = 12.5; phases[4] = 19.0; phases[5] = 25.0;
        phases[6] = 31.0; phases[7] = 36.0; phases[8] = 38.0;
        seed = 12345;

        rst_n = 1'b0;
        d_a = 1'b0;  d_b = 1'b1;  d_c = 1'b1;  sclk_async = 1'b0;

        // ---- Test 1: behaviour in reset ------------------------------------------------
        $display("--- Test 1: outputs during reset (PROVISIONAL reset, D5) ---");
        #(3.0 * T + 3.0);
        check((rise_a === 1'b0) && (fall_a === 1'b0), "A: no pulse in reset");
        check((rise_b === 1'b0) && (fall_b === 1'b0), "B: no pulse in reset (reset value matches input)");
        check((rise_s === 1'b0) && (fall_s === 1'b0), "chain: no pulse in reset");
        check(rise_c === 1'b1, "C: mismatch gives an unintended rise during reset");

        // release reset 10 ns after a rising edge
        @(posedge clk);
        #10.0;
        rst_n  = 1'b1;
        cnt_en = 1'b1;
        #(6.0 * T);
        $display("--- Test 2: no unintended pulses after reset ---");
        check((rise_a_cnt == 0) && (fall_a_cnt == 0), "A: no pulse after reset release");
        check((rise_b_cnt == 0) && (fall_b_cnt == 0), "B: no pulse after reset release");
        check((rise_s_cnt == 0) && (fall_s_cnt == 0), "chain: no pulse after reset release");
        check(rise_c === 1'b0, "C: the unintended rise ends one period after release");

        // ---- Test 3: sustained LOW and sustained HIGH ------------------------------------
        $display("--- Test 3: sustained LOW and sustained HIGH ---");
        mon_a = 1'b1;
        for (i = 0; i < 20; i = i + 1) drive(1'b0);
        check((rise_a_cnt == 0) && (fall_a_cnt == 0), "sustained LOW gives no pulse");

        // ---- Test 4: single rising transition, then sustained HIGH ------------------------
        $display("--- Test 4: rising transition ---");
        cnt_r0 = rise_a_cnt;  cnt_f0 = fall_a_cnt;
        drive(1'b1);
        for (i = 0; i < 20; i = i + 1) drive(1'b1);
        check(rise_a_cnt == cnt_r0 + 1, "exactly one rise pulse");
        check(fall_a_cnt == cnt_f0,     "no fall pulse");
        check(((w_ra - T) < 0.01) && ((T - w_ra) < 0.01), "rise pulse is one clock period wide");

        // ---- Test 5: single falling transition, then sustained LOW ------------------------
        $display("--- Test 5: falling transition ---");
        cnt_r0 = rise_a_cnt;  cnt_f0 = fall_a_cnt;
        drive(1'b0);
        for (i = 0; i < 20; i = i + 1) drive(1'b0);
        check(fall_a_cnt == cnt_f0 + 1, "exactly one fall pulse");
        check(rise_a_cnt == cnt_r0,     "no rise pulse");
        check(((w_fa - T) < 0.01) && ((T - w_fa) < 0.01), "fall pulse is one clock period wide");

        // ---- Test 6: input high for only one clock period -----------------------------------
        $display("--- Test 6: one-clock-wide input pulse ---");
        cnt_r0 = rise_a_cnt;  cnt_f0 = fall_a_cnt;
        drive(1'b1);
        drive(1'b0);
        for (i = 0; i < 10; i = i + 1) drive(1'b0);
        check(rise_a_cnt == cnt_r0 + 1, "one rise pulse");
        check(fall_a_cnt == cnt_f0 + 1, "one fall pulse, directly after the rise pulse");

        // ---- Test 7: input toggles every clock period ---------------------------------------
        $display("--- Test 7: input toggles every clock period ---");
        cnt_r0 = rise_a_cnt;  cnt_f0 = fall_a_cnt;
        for (i = 0; i < 10; i = i + 1) drive((i % 2) == 0);
        for (i = 0; i < 5;  i = i + 1) drive(1'b0);
        check(rise_a_cnt == cnt_r0 + 5, "5 rise pulses for 5 rising transitions");
        check(fall_a_cnt == cnt_f0 + 5, "5 fall pulses for 5 falling transitions");

        // ---- Test 8: random sequence, one value per clock, with a model count ------------------
        $display("--- Test 8: 400 random clock periods, pulse count against a model ---");
        cnt_r0 = rise_a_cnt;  cnt_f0 = fall_a_cnt;
        exp_r = 0;  exp_f = 0;
        vv = 1'b0;  mprev = 1'b0;
        for (i = 0; i < 400; i = i + 1) begin
            rnd = $random(seed);
            if (rnd[1:0] == 2'b00) vv = ~vv;
            if ( vv && !mprev) exp_r = exp_r + 1;
            if (!vv &&  mprev) exp_f = exp_f + 1;
            mprev = vv;
            drive(vv);
        end
        for (i = 0; i < 5; i = i + 1) drive(1'b0);
        if (mprev) exp_f = exp_f + 1;     // the final drive(0) after a 1 is one more fall
        check(rise_a_cnt - cnt_r0 == exp_r, "rise pulses equal rising transitions");
        check(fall_a_cnt - cnt_f0 == exp_f, "fall pulses equal falling transitions");
        $display("  random sequence: %0d rising and %0d falling transitions", exp_r, exp_f);

        check(a_mismatch == 0, "every clock period: rise and fall equal the equations");
        check(a_both == 0,     "rise and fall are never high together");
        check(width_err == 0,  "every pulse is exactly one clock period wide");
        mon_a = 1'b0;

        // ---- Test 9: synchronizer and edge detector together ---------------------------------------
        $display("--- Test 9: sync_2ff + edge_detect, asynchronous input at 9 phases ---");
        for (k = 0; k < 9; k = k + 1) begin
            phase_ns = phases[k];
            new_val  = 1'b1;
            chain_phase_test;
            new_val  = 1'b0;
            chain_phase_test;
        end
        check(s_both == 0, "chain: rise and fall are never high together");

        // ---- Test 10: pulses of the asynchronous input ----------------------------------------------
        $display("--- Test 10: narrow and wide asynchronous pulses ---");
        // 10 ns pulse between two clock edges: never sampled, so no edge at all
        @(posedge clk);
        #5.0;
        cnt_r0 = rise_s_cnt;  cnt_f0 = fall_s_cnt;
        sclk_async = 1'b1;
        #10.0;
        sclk_async = 1'b0;
        #(5.0 * T);
        check((rise_s_cnt == cnt_r0) && (fall_s_cnt == cnt_f0),
              "10 ns pulse between two edges gives no pulse (missed)");

        // 45 ns pulse covers one clock edge: one period high after synchronization
        @(posedge clk);
        #5.0;
        cnt_r0 = rise_s_cnt;  cnt_f0 = fall_s_cnt;
        sclk_async = 1'b1;
        #45.0;
        sclk_async = 1'b0;
        #(6.0 * T);
        check(rise_s_cnt == cnt_r0 + 1, "45 ns pulse gives one rise pulse");
        check(fall_s_cnt == cnt_f0 + 1, "45 ns pulse gives one fall pulse");
        t_end = t_fs - t_rs;
        check(((t_end - T) < 0.01) && ((T - t_end) < 0.01),
              "fall pulse starts one period after the rise pulse");

        // ---- Test 11: reset while the chain is active -----------------------------------------------------
        $display("--- Test 11: asynchronous reset with the input held HIGH ---");
        mon_a = 1'b0;
        drive(1'b0);                     // instance A input low
        cnt_a_r = rise_a_cnt;  cnt_a_f = fall_a_cnt;
        sclk_async = 1'b1;
        #(5.0 * T);
        @(posedge clk);
        #7.0;
        rst_n = 1'b0;                    // asserted in the middle of a clock period
        #1.0;
        check((rise_s === 1'b0) && (fall_s === 1'b0) && (sclk_s === 1'b0),
              "chain: outputs cleared at once, no pulse");
        check((rise_a === 1'b0) && (fall_a === 1'b0), "A: no pulse");
        check((rise_b === 1'b0) && (fall_b === 1'b0), "B: no pulse");
        check(rise_c === 1'b1, "C: mismatch gives an unintended rise during reset");
        #(3.0 * T);
        check((rise_s === 1'b0) && (fall_s === 1'b0), "chain: no pulse while reset is held");
        cnt_r0 = rise_s_cnt;  cnt_f0 = fall_s_cnt;
        @(posedge clk);
        #10.0;
        rst_n = 1'b1;
        #(6.0 * T);
        // the pin really is HIGH, so after release the chain reports one rising edge
        check(rise_s_cnt == cnt_r0 + 1, "chain: one rise pulse after release (pin is HIGH)");
        check(fall_s_cnt == cnt_f0,     "chain: no fall pulse after release");
        check(rise_c === 1'b0,          "C: unintended rise has ended");
        check((rise_a_cnt == cnt_a_r) && (fall_a_cnt == cnt_a_f), "A: no pulse after release");
        check((rise_b_cnt == 0) && (fall_b_cnt == 0), "B: no pulse at any time (reset value matches)");

        // ---- summary ------------------------------------------------------------------------------------------
        $display("----------------------------------------------");
        if (errors == 0) $display("ALL TESTS PASSED (%0d checks)", checks);
        else             $display("FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end

    // watchdog
    initial begin
        #400000.0;
        $display("FAILED: timeout");
        $finish;
    end

endmodule
