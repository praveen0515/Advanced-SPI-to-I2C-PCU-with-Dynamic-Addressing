    input wire clk,       // Main System Clock
    input wire reset,
    
    // SPI Bus Interfaces
    input wire spi_sck,
    input wire spi_ss,
    input wire spi_mosi,
    output wire spi_miso,
    
    // I2C Bus Interfaces
    inout wire i2c_sda,
    output wire i2c_scl
);

    // Interconnect Wires
    wire [15:0] fifo_din, fifo_dout;
    wire fifo_wr_en, fifo_rd_en, fifo_empty, fifo_full;
    wire [7:0] i2c_read_data;
    wire i2c_data_ready;

    // SPI Front-End
    spi_slave_sync spi_front_end (
        .clk(clk),
        .reset(reset),
        .spi_sck(spi_sck),
        .spi_ss(spi_ss),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_miso),
        .fifo_din(fifo_din),
        .fifo_wr_en(fifo_wr_en),
        .i2c_read_data(i2c_read_data),
        .i2c_data_ready(i2c_data_ready)
    );

    // FIFO Buffer Core
    fifo #(.DATA_WIDTH(16), .ADDR_WIDTH(4)) core_buffer (
        .clk(clk),
        .reset(reset),
        .wr_en(fifo_wr_en),
        .rd_en(fifo_rd_en),
        .din(fifo_din),
        .dout(fifo_dout),
        .empty(fifo_empty),
        .full(fifo_full)
    );

    // I2C Back-End Engine
    i2c_master_advanced i2c_back_end (
        .clk(clk),
        .reset(reset),
        .fifo_empty(fifo_empty),
        .fifo_data(fifo_dout),
        .fifo_rd_en(fifo_rd_en),
        .i2c_sda(i2c_sda),
        .i2c_scl(i2c_scl),
        .data_out_to_spi(i2c_read_data),
        .data_ready(i2c_data_ready)
    );

endmodule

