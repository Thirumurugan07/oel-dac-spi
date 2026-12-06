module reg_bank (
    input             clk,
    input             rst_n,

    // from the SPI slave
    input      [6:0]  addr,
    input      [7:0]  wdata,
    input             we,
    output reg [7:0]  rdata,

    // to the analog side
    output reg [7:0]  dac_code,
    output reg        dac_en,
    output reg        adc_en,

    // from the analog side (not read yet, used when ADC_RESULT is added)
    input      [3:0]  adc_result
);

    // register addresses
    localparam ADDR_ID       = 7'h00;
    localparam ADDR_CTRL     = 7'h01;
    localparam ADDR_DAC_CODE = 7'h03;

    // write side: clocked, this is the actual storage
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // reset values of all writable registers
            dac_code <= 8'h00;
            dac_en   <= 1'b0;
            adc_en   <= 1'b0;
        end else if (we) begin
            case (addr)
                ADDR_CTRL: begin
                    dac_en <= wdata[0];
                    adc_en <= wdata[1];
                end
                ADDR_DAC_CODE: dac_code <= wdata;
                // ADDR_ID is read only, so it does not appear here
                default: ;   // unused address: write is ignored
            endcase
        end
        // if we = 0, nothing is assigned and all registers keep their value
    end

    // read side: combinational, selects what goes on rdata
    always @(*) begin
        case (addr)
            ADDR_ID:       rdata = 8'hA5;
            ADDR_CTRL:     rdata = {6'b000000, adc_en, dac_en};
            ADDR_DAC_CODE: rdata = dac_code;
            default:       rdata = 8'h00;   // unused address reads 0, avoids a latch
        endcase
    end

endmodule