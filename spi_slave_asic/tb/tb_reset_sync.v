// =============================================================================
// Testbench for reset_sync, and for its use with sync_2ff and edge_detect
//
// Run from the project root:  make sim_reset
// Waveform:                   sim/waveforms/reset_sync.vcd  (open with GTKWave)
//
// What reset_sync must do (see docs/03_reset_synchronizer.md)
//   - por_n going LOW  : rst_n goes low AT ONCE (asynchronous), no clock needed
//   - por_n going HIGH : rst_n goes high at the SECOND rising clock edge after
//                        that, so 1 to 2 clock periods later, and always
//                        right after a clock edge (synchronous release)
//   - a short por_n pulse is stretched to at least one clock period
//
// What this testbench can and cannot show
//   It checks the LOGICAL behaviour. It cannot show recovery/removal timing or
//   metastability of the first flip-flop when por_n rises right at a clock
//   edge. That is a job for static timing analysis of the real netlist.
//
// Circuit under test (all modules share the 26 MHz clock and the rst_n made
// by reset_sync):
//   por_n --> reset_sync --> rst_n --> sync_2ff x3 (SCLK, CS_n, MOSI)
//                                      edge_detect x2 (SCLK, CS_n)
// The pins idle at SCLK = 0, CS_n = 1, MOSI = 0, which equal the RESET_VALUE
// of the synchronizers and edge detectors. Then no edge pulse may ever appear.
// =============================================================================

`timescale 1ns/1ps

module tb_reset_sync;

    // ---- 26 MHz clock: period 38.462 ns ------------------------------------------
    localparam real T    = 38.462;
    localparam real HALF = 19.231;

    reg  clk;
    reg  clk_en;        // 0 stops the clock (used in test 5)
    reg  por_n;
    wire rst_n;

    reg  sclk_pin;
    reg  cs_pin;
    reg  mosi_pin;

    wire sclk_s, cs_s, mosi_s;
    wire sclk_rise, sclk_fall, cs_rise, cs_fall;

    // ---- device under test ---------------------------------------------------------
    reset_sync u_rs (.clk(clk), .por_n(por_n), .rst_n(rst_n));

    sync_2ff #(.RESET_VALUE(1'b0)) u_s_sclk (.clk(clk), .rst_n(rst_n), .d_async(sclk_pin), .q_sync(sclk_s));
    sync_2ff #(.RESET_VALUE(1'b1)) u_s_cs   (.clk(clk), .rst_n(rst_n), .d_async(cs_pin),   .q_sync(cs_s));
    sync_2ff #(.RESET_VALUE(1'b0)) u_s_mosi (.clk(clk), .rst_n(rst_n), .d_async(mosi_pin), .q_sync(mosi_s));

    edge_detect #(.RESET_VALUE(1'b0)) u_e_sclk (.clk(clk), .rst_n(rst_n), .d_sync(sclk_s), .rise(sclk_rise), .fall(sclk_fall));
    edge_detect #(.RESET_VALUE(1'b1)) u_e_cs   (.clk(clk), .rst_n(rst_n), .d_sync(cs_s),   .rise(cs_rise),   .fall(cs_fall));

    // ---- clock ---------------------------------------------------------------------
    initial clk = 1'b0;
    always #(HALF) if (clk_en) clk = ~clk;

    // ---- bookkeeping ---------------------------------------------------------------
    integer checks;
    integer errors;

    real    last_pos;        // time of the latest rising clock edge
    real    t_rel;           // time at which por_n was released
    real    t_ass;           // time at which por_n was asserted
    real    t_rise;          // time of the latest rising edge of rst_n
    real    t_fall;          // time of the latest falling edge of rst_n
    real    pos_at_rise;     // last clock edge before rst_n rose
    real    t_second;        // time of the 2nd clock edge after por_n release
    integer rise_count;      // number of rising edges of rst_n
    integer edges_since;     // clock edges since release
    reg     armed;           // counts edges after release while 1

    integer n_sr, n_sf, n_cr, n_cf;   // edge pulses seen at the clock edges
    reg     cnt_en;

    // test parameters (global, to keep the tasks simple)
    real    ph_ns;
    real    exp_t;
    integer rc0;
    integer i;
    real    phases [0:8];

    initial begin
        checks = 0; errors = 0;
        last_pos = 0.0; t_rel = 0.0; t_ass = 0.0; t_rise = 0.0; t_fall = 0.0;
        pos_at_rise = 0.0; t_second = 0.0;
        rise_count = 0; edges_since = 0; armed = 1'b0;
        n_sr = 0; n_sf = 0; n_cr = 0; n_cf = 0; cnt_en = 1'b0;
    end

    always @(posedge clk) last_pos = $realtime;

    // count clock edges after a release (the 2nd one releases rst_n)
    always @(posedge clk) begin
        if (armed) begin
            edges_since = edges_since + 1;
            if (edges_since == 2) t_second = $realtime;
        end
    end

    always @(posedge rst_n) begin
        t_rise      = $realtime;
        pos_at_rise = last_pos;
        rise_count  = rise_count + 1;
    end

    always @(negedge rst_n) t_fall = $realtime;

    // Each edge pulse lasts one clock period, so sampling at the next rising
    // clock edge counts it exactly once.
    always @(posedge clk) begin
        if (cnt_en) begin
            if (sclk_rise === 1'b1) n_sr = n_sr + 1;
            if (sclk_fall === 1'b1) n_sf = n_sf + 1;
            if (cs_rise   === 1'b1) n_cr = n_cr + 1;
            if (cs_fall   === 1'b1) n_cf = n_cf + 1;
        end
    end

    // ---- helper tasks -----------------------------------------------------------------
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

    // Release por_n ph_ns after a rising clock edge, then wait 3 periods.
    task release_at;
        begin
            @(posedge clk);
            #(ph_ns);
            t_rel       = $realtime;
            edges_since = 0;
            t_second    = 0.0;
            rc0         = rise_count;
            armed       = 1'b1;
            por_n       = 1'b1;
            #(3.0 * T);
            armed       = 1'b0;
        end
    endtask

    // Assert por_n ph_ns after a rising clock edge. It does not wait.
    task assert_at;
        begin
            @(posedge clk);
            #(ph_ns);
            t_ass = $realtime;
            por_n = 1'b0;
        end
    endtask

    // ---- test sequence -------------------------------------------------------------------
    initial begin
        $dumpfile("sim/waveforms/reset_sync.vcd");
        $dumpvars(0, tb_reset_sync);

        phases[0] = 0.5;   phases[1] = 5.0;   phases[2] = 10.0;
        phases[3] = 15.0;  phases[4] = 19.231; phases[5] = 25.0;
        phases[6] = 30.0;  phases[7] = 35.0;  phases[8] = 38.0;

        // Start with no reset and idle pins. por_n starts at 1 so that the
        // later fall to 0 is a real falling edge (see the note in reset_sync.v).
        clk_en   = 1'b1;
        por_n    = 1'b1;
        sclk_pin = 1'b0;
        cs_pin   = 1'b1;
        mosi_pin = 1'b0;

        // ---- Test 1: power-up, asynchronous assertion --------------------------------
        // por_n falls at 5 ns, BEFORE the first rising clock edge at 19.2 ns.
        // The reset must act at once. The modules behind it must show their
        // reset values and no edge pulse.
        $display("--- Test 1: power-up, asynchronous assertion ---");
        #5.0;
        por_n = 1'b0;
        #1.0;
        check(rst_n === 1'b0,  "rst_n is low 1 ns after por_n fell, before any clock edge");
        check(sclk_s === 1'b0, "SCLK synchronizer output is at its reset value 0");
        check(cs_s   === 1'b1, "CS_n synchronizer output is at its reset value 1");
        check(mosi_s === 1'b0, "MOSI synchronizer output is at its reset value 0");
        check((sclk_rise === 1'b0) && (sclk_fall === 1'b0), "no SCLK edge pulse in reset");
        check((cs_rise   === 1'b0) && (cs_fall   === 1'b0), "no CS_n edge pulse in reset");

        // ---- Test 2: reset stays asserted while por_n is low ----------------------------
        $display("--- Test 2: reset is held while por_n is low ---");
        #(5.0 * T);
        check(rst_n === 1'b0, "rst_n still low after 5 clock periods with por_n low");
        cnt_en = 1'b1;     // from here, every edge pulse is counted

        // ---- Test 3: synchronous release at 9 different phases ---------------------------
        // por_n rises ph_ns after a clock edge. rst_n must rise at the second
        // clock edge after that, which is 2T - ph_ns after por_n rose.
        $display("--- Test 3: synchronous release, 9 phases ---");
        for (i = 0; i < 9; i = i + 1) begin
            ph_ns = phases[i];
            release_at;
            exp_t = t_rel + 2.0 * T - ph_ns;
            $display("  phase %6.2f ns: rst_n rose %7.3f ns after por_n (expected %7.3f ns)",
                     ph_ns, t_rise - t_rel, exp_t - t_rel);
            check(rst_n === 1'b1,                               "rst_n is high 3 periods after release");
            check(rise_count == rc0 + 1,                        "rst_n rose exactly once, no glitch");
            check(((t_rise - pos_at_rise) < 0.005) && ((pos_at_rise - t_rise) < 0.005),
                                                                "rst_n rose right at a clock edge");
            check(((t_rise - t_second) < 0.005) && ((t_second - t_rise) < 0.005),
                                                                "rst_n rose at the 2nd clock edge after release");
            check(((t_rise - exp_t) < 0.01) && ((exp_t - t_rise) < 0.01),
                                                                "delay equals 2 periods minus phase");
            check(((t_rise - t_rel) > T - 0.005) && ((t_rise - t_rel) < 2.0 * T + 0.005),
                                                                "delay is between 1 and 2 clock periods");
            // reassert (off-edge, asynchronous) and hold for a few periods
            ph_ns = 7.0;
            assert_at;
            #(3.0 * T);
        end
        check((n_sr == 0) && (n_sf == 0) && (n_cr == 0) && (n_cf == 0),
              "idle pins: no edge pulse in 9 reset and release cycles");

        // ---- Test 4: asynchronous assertion at 7 phases --------------------------------------
        // With rst_n high, por_n falls in the middle of a clock period. rst_n
        // must fall at once, not at the next clock edge.
        $display("--- Test 4: asynchronous assertion at several phases ---");
        phases[0] = 0.5;  phases[1] = 5.0;  phases[2] = 10.0; phases[3] = 19.231;
        phases[4] = 25.0; phases[5] = 30.0; phases[6] = 36.0;
        for (i = 0; i < 7; i = i + 1) begin
            ph_ns = 10.0;
            release_at;                 // rst_n is high after this
            ph_ns = phases[i];
            assert_at;
            #0.1;
            check(rst_n === 1'b0, "rst_n low 0.1 ns after por_n fell, between clock edges");
            check(((t_fall - t_ass) < 0.005) && ((t_ass - t_fall) < 0.005),
                                  "rst_n fell at the same instant as por_n");
            #(3.0 * T);
        end

        // ---- Test 5: assertion works with a stopped clock, release does not --------------------
        $display("--- Test 5: stopped clock ---");
        ph_ns = 10.0;
        release_at;
        @(negedge clk);
        clk_en = 1'b0;                  // the clock stops (low)
        #5.0;
        por_n = 1'b0;
        #1.0;
        check(rst_n === 1'b0, "reset asserts with the clock stopped");
        #200.0;
        por_n = 1'b1;
        #100.0;
        check(rst_n === 1'b0, "release needs the clock: rst_n stays low, clock stopped");
        rc0    = rise_count;
        clk_en = 1'b1;                  // the clock runs again
        #(4.0 * T);
        check(rst_n === 1'b1,           "rst_n high after the clock runs again");
        check(rise_count == rc0 + 1,    "rst_n rose exactly once after the clock restarted");

        // ---- Test 6: a short por_n pulse is stretched ------------------------------------------
        // por_n is low for only 3 ns, with no clock edge inside the pulse.
        $display("--- Test 6: short por_n pulse ---");
        rc0 = rise_count;
        @(posedge clk);
        #10.0;
        t_ass = $realtime;
        por_n = 1'b0;
        #3.0;
        por_n = 1'b1;
        #(4.0 * T);
        check(rst_n === 1'b1, "rst_n high again after the pulse");
        check(rise_count == rc0 + 1, "one reset pulse, one release");
        check((t_rise - t_ass) > T, "rst_n was held low longer than one clock period");
        check(((t_rise - pos_at_rise) < 0.005) && ((pos_at_rise - t_rise) < 0.005),
              "stretched release also happens at a clock edge");

        // ---- Test 7: pin NOT idle when reset ends ------------------------------------------------
        // CS_n goes low while the chip is still in reset. The synchronizers are
        // held at their reset values, so no pulse can appear in reset. After the
        // release the pin level is really low, and ONE falling-edge pulse on
        // CS_n is the correct result. (Whether the frame controller accepts such
        // a frame is an open decision, see docs/open_decisions.md.)
        $display("--- Test 7: CS_n low while reset ends ---");
        check((n_sr == 0) && (n_sf == 0) && (n_cr == 0) && (n_cf == 0),
              "no edge pulse seen so far in tests 4, 5 and 6");
        ph_ns = 7.0;
        assert_at;
        #(3.0 * T);
        cs_pin = 1'b0;
        #(3.0 * T);
        check(cs_s === 1'b1,  "CS_n synchronizer ignores the pin while in reset");
        check(n_cf == 0,      "no CS_n pulse while in reset");
        ph_ns = 15.0;
        release_at;
        #(5.0 * T);
        check(cs_s === 1'b0,  "after release the synchronizer follows the pin");
        check(n_cf == 1,      "exactly one falling CS_n pulse after release");
        check((n_cr == 0) && (n_sr == 0) && (n_sf == 0),
                              "no other edge pulse");
        cs_pin = 1'b1;
        #(5.0 * T);
        check(n_cr == 1,      "one rising CS_n pulse when the pin goes high");
        check(n_cf == 1,      "still only one falling CS_n pulse");

        // ---- summary ------------------------------------------------------------------------
        $display("----------------------------------------------");
        if (errors == 0)
            $display("ALL TESTS PASSED (%0d checks)", checks);
        else
            $display("FAILED: %0d of %0d checks", errors, checks);
        $finish;
    end

    // watchdog
    initial begin
        #2000000.0;
        $display("FAILED: timeout");
        $finish;
    end

endmodule
