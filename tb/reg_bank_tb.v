module reg_bank_tb;

    // inputs of the DUT (device under test) are reg, because we drive them
    reg        clk;
    reg        rst_n;
    reg  [6:0] addr;
    reg  [7:0] wdata;
    reg        we;
    reg  [3:0] adc_result;

    // outputs of the DUT are wire, because we only look at them
    wire [7:0] rdata;
    wire [7:0] dac_code;
    wire       dac_en;
    wire       adc_en;

    integer errors;

    // the DUT: connect every port by name
    reg_bank dut (
        .clk(clk),
        .rst_n(rst_n),
        .addr(addr),
        .wdata(wdata),
        .we(we),
        .rdata(rdata),
        .dac_code(dac_code),
        .dac_en(dac_en),
        .adc_en(adc_en),
        .adc_result(adc_result)
    );

    // clock: flips every 5 time units, so one period is 10
    initial clk = 0;
    always #5 clk = ~clk;

    // helper 1: write value d to address a (one clock cycle with we = 1)
    task write_reg(input [6:0] a, input [7:0] d);
        begin
            addr  = a;
            wdata = d;
            we    = 1;
            @(posedge clk);
            #1;
            we    = 0;
        end
    endtask

    // helper 2: read address a and compare with the expected value
    task read_check(input [6:0] a, input [7:0] expected);
        begin
            addr = a;
            #1;
            if (rdata !== expected) begin
                $display("FAIL: read addr %h got %h expected %h", a, rdata, expected);
                errors = errors + 1;
            end else begin
                $display("PASS: read addr %h = %h", a, rdata);
            end
        end
    endtask

    initial begin
        $dumpfile("sim/reg_bank.vcd");
        $dumpvars(0, reg_bank_tb);

        errors     = 0;
        rst_n      = 0;
        addr       = 0;
        wdata      = 0;
        we         = 0;
        adc_result = 0;

        // release reset after a short time
        #12;
        rst_n = 1;
        @(posedge clk);
        #1;

        // Test 1: reset values
        read_check(7'h00, 8'hA5);   // ID
        read_check(7'h01, 8'h00);   // CTRL
        read_check(7'h03, 8'h00);   // DAC_CODE

        // Test 2: write DAC_CODE = 3C, read it back, check the output wires
        // YOU: write_reg(...); read_check(...);
        // and check dac_code directly, like in the dac_reg testbench
        write_reg(7'h03, 8'h3C);
        read_check(7'h03, 8'h3C);

        if (dac_code !== 8'h3C) begin
            $display("FAIL: dac_code wire is %h expected 3C", dac_code);
            errors = errors + 1;
        end
        // Test 3: write CTRL = 03, check dac_en and adc_en are 1 and read CTRL back
        // YOU
        write_reg(7'h01, 8'h03);
        read_check(7'h01, 8'h03);

        
        if (dac_en !== 1'b1 || adc_en !== 1'b1) begin
            $display("FAIL: enable wires dac_en=%b adc_en=%b expected 1 1", dac_en, adc_en);
            errors = errors + 1;
        end
        // Test 4: write to the ID address (00) with FF, then read it: must still be A5
        // YOU
        write_reg(7'h00, 8'hFF);
        read_check(7'h00, 8'hA5);

        // Test 5: read an unused address (for example 55): must be 00
        // YOU
        read_check(7'h55, 8'h00);

                // Test 6: earlier writes did not disturb other registers
        read_check(7'h03, 8'h3C);
        read_check(7'h01, 8'h03);

        // Test 7: a write to an unused address is ignored
        write_reg(7'h55, 8'hFF);
        read_check(7'h03, 8'h3C);
        read_check(7'h01, 8'h03);

        // Test 8: asynchronous reset clears everything
        rst_n = 0;
        #1;
        if (dac_code !== 8'h00 || dac_en !== 1'b0 || adc_en !== 1'b0) begin
            $display("FAIL: reset did not clear the registers");
            errors = errors + 1;
        end
        rst_n = 1;
        #1;
        read_check(7'h03, 8'h00);
        read_check(7'h01, 8'h00);

        if (errors == 0)
            $display("ALL TESTS PASSED");
        else
            $display("%0d TESTS FAILED", errors);

        $finish;
    end

endmodule