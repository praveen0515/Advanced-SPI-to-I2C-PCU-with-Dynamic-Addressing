`timescale 1ns / 1ps

module tb_top;
    reg clk;
    reg spi_clk_base;
    reg reset;
    reg start;
    reg [15:0] spi_tx_data;
    
    wire mosi, miso, ss, done;
    wire [15:0] spi_rx_data;
    wire i2c_sda;
    wire i2c_scl;

    // 1. System Clock Generation (Fast - 50MHz)
    initial begin 
        clk = 0; 
        forever #10 clk = ~clk; 
    end

    // 2. SPI Master Clock Generation (Slower - 12.5MHz)
    // This allows the PCU to properly oversample the SPI lines!
    initial begin
        spi_clk_base = 0;
        forever #40 spi_clk_base = ~spi_clk_base;
    end

    // 3. Gated SPI Clock sent to the PCU
    wire spi_sck = (ss == 0) ? ~spi_clk_base : 1'b0;

    // 4. Instantiate the SPI Master FSM (Run on the slower clock!)
    spi_master_tb_fsm master (
        .clk(spi_clk_base), 
        .reset(reset),
        .data_in(spi_tx_data),
        .start(start),
        .mosi(mosi),
        .ss(ss),
        .done(done),
        .miso(miso),
        .data_out(spi_rx_data)
    );

    // 5. Instantiate the Protocol Conversion Unit (Run on the fast system clock)
    pcu_top uut (
        .clk(clk),
        .reset(reset),
        .spi_sck(spi_sck),
        .spi_ss(ss),
        .spi_mosi(mosi),
        .spi_miso(miso),
        .i2c_sda(i2c_sda),
        .i2c_scl(i2c_scl)
    );

    // 6. Hardware Simulation: I2C Pull-up Resistors
    pullup(i2c_sda);
    pullup(i2c_scl);

    // 7. Test Sequence
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_top);

        reset = 1;
        start = 0;
        spi_tx_data = 16'b0;
        #100 reset = 0;

        // TEST 1: Send a 16-bit Write Command Packet (0xAA, 0xCC)
        #100;
        spi_tx_data = 16'b10101010_11001100;
        start = 1;
        #80 start = 0; // Hold start for one spi_clk cycle

        // Wait 100,000ns (100us) to see the entire slow I2C transmission
        #100000;
        
        $display("Simulation Complete.");
        $finish;
    end
endmodule