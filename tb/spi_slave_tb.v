module spi_slave_tb;

    reg clk;
    reg rst_n;
    reg spi_sclk;
    reg spi_cs_n;
    reg spi_mosi;

    integer errors;

    spi_slave dut (
        .clk(clk),
        .rst_n(rst_n),
        .spi_sclk(spi_sclk),
        .spi_cs_n(spi_cs_n),
        .spi_mosi(spi_mosi)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    // helper 1: wait for one clock edge, then a moment for signals to settle
    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    // helper 2: compare one signal with its expected value
    task check1(input actual, input expected, input [8*14-1:0] name);
        begin
            if (actual !== expected) begin
                $display("FAIL: %0s = %b expected %b", name, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("sim/spi_slave.vcd");
        $dumpvars(0, spi_slave_tb);

        errors   = 0;
        rst_n    = 0;
        spi_sclk = 0;
        spi_cs_n = 1;
        spi_mosi = 0;

        #12;
        rst_n = 1;
        tick;

        // Test 1: SCLK goes high -> rising pulse, exactly one clock, two clocks later
        spi_sclk = 1;
        tick;
        check1(dut.sclk_s2,     1'b0, "sclk_s2");
        check1(dut.sclk_rising, 1'b0, "sclk_rising");
        tick;
        check1(dut.sclk_s2,     1'b1, "sclk_s2");
        check1(dut.sclk_rising, 1'b1, "sclk_rising");
        tick;
        check1(dut.sclk_rising, 1'b0, "sclk_rising");

        // Test 2: SCLK goes low -> falling pulse
        spi_sclk = 0;
        tick;
        check1(dut.sclk_falling, 1'b0, "sclk_falling");
        tick;
        check1(dut.sclk_s2,      1'b0, "sclk_s2");
        check1(dut.sclk_falling, 1'b1, "sclk_falling");
        tick;
        check1(dut.sclk_falling, 1'b0, "sclk_falling");

        // Test 3: CS goes low -> cs_falling pulse (frame starts)
        spi_cs_n = 0;
        tick;
        check1(dut.cs_falling, 1'b0, "cs_falling");
        tick;
        check1(dut.cs_falling, 1'b1, "cs_falling");
        tick;
        check1(dut.cs_falling, 1'b0, "cs_falling");

        // Test 4: CS goes high -> cs_rising pulse (frame ends)
        spi_cs_n = 1;
        tick;
        check1(dut.cs_rising, 1'b0, "cs_rising");
        tick;
        check1(dut.cs_rising, 1'b1, "cs_rising");
        tick;
        check1(dut.cs_rising, 1'b0, "cs_rising");

        // Test 5: MOSI follows through the two flip-flops, two clocks later
        spi_mosi = 1;
        tick;
        check1(dut.mosi_s2, 1'b0, "mosi_s2");
        tick;
        check1(dut.mosi_s2, 1'b1, "mosi_s2");

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("%0d TESTS FAILED", errors);

        $finish;
    end

endmodule