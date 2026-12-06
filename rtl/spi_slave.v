module spi_slave (
    input  clk,
    input  rst_n,
    input  spi_sclk,
    input  spi_cs_n,
    input  spi_mosi
);

    // two flip-flops per input (the synchronizers)
    reg sclk_s1, sclk_s2;
    reg cs_n_s1, cs_n_s2;
    reg mosi_s1, mosi_s2;

    // one more flip-flop each: the value one clock ago
    reg sclk_delayed;
    reg cs_n_delayed;

    // one-clock pulses made from comparing "now" with "one clock ago"
    wire sclk_rising;
    wire sclk_falling;
    wire cs_falling;    // frame starts (CS just went low)
    wire cs_rising;     // frame ends   (CS just went high)

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // idle levels: SCLK low (mode 0), CS not selected, MOSI low
            sclk_s1      <= 1'b0;
            sclk_s2      <= 1'b0;
            sclk_delayed <= 1'b0;
            cs_n_s1      <= 1'b1;
            cs_n_s2      <= 1'b1;
            cs_n_delayed <= 1'b1;
            mosi_s1      <= 1'b0;
            mosi_s2      <= 1'b0;
        end else begin
            // synchronizer chains
            sclk_s1 <= spi_sclk;
            sclk_s2 <= sclk_s1;
            cs_n_s1 <= spi_cs_n;
            cs_n_s2 <= cs_n_s1;
            mosi_s1 <= spi_mosi;
            mosi_s2 <= mosi_s1;

            // previous values, for edge detection
            sclk_delayed <= sclk_s2;
            cs_n_delayed <= cs_n_s2;
        end
    end

    // edge pulses (plain gates, no clock, no storage)
    assign sclk_rising  =  sclk_s2 & ~sclk_delayed;
    assign sclk_falling = ~sclk_s2 &  sclk_delayed;
    assign cs_falling   = ~cs_n_s2 &  cs_n_delayed;
    assign cs_rising    =  cs_n_s2 & ~cs_n_delayed;

endmodule