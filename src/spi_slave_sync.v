`timescale 1ns / 1ps

module spi_slave_sync (
    input wire clk,          // Main system clock (e.g. 50MHz)
    input wire reset,
    
    // External SPI Pins
    input wire spi_sck,
    input wire spi_ss,
    input wire spi_mosi,
    output wire spi_miso,
    
    // Internal FIFO Interface
    output reg [15:0] fifo_din,
    output reg fifo_wr_en,
    
    // Internal I2C Return Interface
    input wire [7:0] i2c_read_data,
    input wire i2c_data_ready
);
    // Synchronize SPI inputs to system clock domain
    reg [2:0] sck_sync, ss_sync, mosi_sync;
    always @(posedge clk) begin
        if (reset) begin
            sck_sync <= 3'b0; 
            ss_sync <= 3'b111; 
            mosi_sync <= 3'b0;
        end else begin
            sck_sync <= {sck_sync[1:0], spi_sck};
            ss_sync <= {ss_sync[1:0], spi_ss};
            mosi_sync <= {mosi_sync[1:0], spi_mosi};
        end
    end

    wire sck_rise = (sck_sync[2:1] == 2'b01);
    wire sck_fall = (sck_sync[2:1] == 2'b10);
    wire ss_active = ~ss_sync[1];
    wire mosi_bit = mosi_sync[1];

    reg [15:0] shift_reg;
    reg [4:0] bit_cnt;
    reg [7:0] tx_reg;
    reg miso_reg;

    assign spi_miso = (ss_active) ? miso_reg : 1'bz;

    // Latch incoming I2C read data
    always @(posedge clk) begin
        if (reset) tx_reg <= 8'b0;
        else if (i2c_data_ready) tx_reg <= i2c_read_data;
    end

    // SPI Capture & Shift Logic
    always @(posedge clk) begin
        if (reset) begin
            shift_reg <= 0;
            bit_cnt <= 0;
            fifo_wr_en <= 0;
            fifo_din <= 0;
            miso_reg <= 0;
        end else begin
            fifo_wr_en <= 0; // Default off
            
            if (ss_active) begin
                if (sck_rise) begin
                    shift_reg <= {shift_reg[14:0], mosi_bit};
                    bit_cnt <= bit_cnt + 1;
                    
                    // Push completed 16-bit packet to FIFO
                    if (bit_cnt == 15) begin
                        fifo_din <= {shift_reg[14:0], mosi_bit};
                        fifo_wr_en <= 1;
                    end
                end
                if (sck_fall) begin
                    // Shift out the buffered read data onto MISO
                    if (bit_cnt >= 8)
                        miso_reg <= tx_reg[15 - bit_cnt]; 
                    else
                        miso_reg <= 0;
                end
            end else begin
                bit_cnt <= 0;
            end
        end
    end
endmodule
