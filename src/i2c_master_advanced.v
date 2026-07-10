`timescale 1ns / 1ps

module i2c_master_advanced (
    input wire clk,
    input wire reset,
    
    // FIFO Interface
    input wire fifo_empty,
    input wire [15:0] fifo_data,
    output reg fifo_rd_en,
    
    // External I2C Pins
    inout wire i2c_sda,
    output reg i2c_scl,
    
    // Return data back to SPI Module
    output reg [7:0] data_out_to_spi,
    output reg data_ready
);

    // Clock Divider for I2C Frequency
    parameter DIVIDER = 50; // Adjust based on sys_clk to achieve ~100kHz-400kHz
    reg [7:0] clk_cnt;
    reg i2c_tick;

    always @(posedge clk) begin
        if (reset) begin
            clk_cnt <= 0;
            i2c_tick <= 0;
        end else begin
            if (clk_cnt == DIVIDER - 1) begin
                clk_cnt <= 0;
                i2c_tick <= 1;
            end else begin
                clk_cnt <= clk_cnt + 1;
                i2c_tick <= 0;
            end
        end
    end

    // FSM States
    localparam IDLE = 0, POP = 1, START1 = 2, START2 = 3,
               TX_BIT1 = 4, TX_BIT2 = 5, TX_BIT3 = 6,
               RX_ACK1 = 7, RX_ACK2 = 8, RX_ACK3 = 9,
               RX_BIT1 = 10, RX_BIT2 = 11, RX_BIT3 = 12,
               TX_ACK1 = 13, TX_ACK2 = 14, TX_ACK3 = 15,
               STOP1 = 16, STOP2 = 17, STOP3 = 18;

    reg [4:0] state;
    reg [7:0] target_addr_rw;
    reg [7:0] tx_data;
    reg [7:0] rx_data;
    reg [3:0] bit_cnt;
    reg is_read;
    reg byte_phase; // 0 for address phase, 1 for data phase

    reg sda_out;
    reg sda_dir; // 1 for Output, 0 for Input/Listen
    assign i2c_sda = sda_dir ? sda_out : 1'bz;

    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            fifo_rd_en <= 0;
            i2c_scl <= 1;
            sda_out <= 1;
            sda_dir <= 1;
            data_ready <= 0;
        end else begin
            fifo_rd_en <= 0; 
            data_ready <= 0; 
            
            if (i2c_tick) begin
                case (state)
                    IDLE: begin
                        i2c_scl <= 1; sda_out <= 1; sda_dir <= 1;
                        if (!fifo_empty) begin
                            fifo_rd_en <= 1;
                            state <= POP;
                        end
                    end
                    POP: begin
                        target_addr_rw <= fifo_data[15:8];
                        tx_data <= fifo_data[7:0];
                        is_read <= fifo_data[8]; // R/W is LSB of Address Byte
                        byte_phase <= 0;
                        state <= START1;
                    end
                    
                    START1: begin sda_dir <= 1; sda_out <= 0; i2c_scl <= 1; state <= START2; end
                    START2: begin sda_dir <= 1; sda_out <= 0; i2c_scl <= 0; state <= TX_BIT1; bit_cnt <= 7; end

                    // Transmit 8 bits (Address or Payload)
                    TX_BIT1: begin sda_dir <= 1; sda_out <= (byte_phase == 0) ? target_addr_rw[bit_cnt] : tx_data[bit_cnt]; i2c_scl <= 0; state <= TX_BIT2; end
                    TX_BIT2: begin i2c_scl <= 1; state <= TX_BIT3; end
                    TX_BIT3: begin
                        i2c_scl <= 0;
                        if (bit_cnt == 0) state <= RX_ACK1;
                        else begin bit_cnt <= bit_cnt - 1; state <= TX_BIT1; end
                    end

                    // Receive Slave ACK
                    RX_ACK1: begin sda_dir <= 0; i2c_scl <= 0; state <= RX_ACK2; end
                    RX_ACK2: begin i2c_scl <= 1; state <= RX_ACK3; end 
                    RX_ACK3: begin
                        i2c_scl <= 0;
                        if (i2c_sda == 1) state <= STOP1; // NACK received, abort
                        else if (byte_phase == 0) begin
                            // Address was ACKed
                            if (is_read) begin state <= RX_BIT1; bit_cnt <= 7; end
                            else begin byte_phase <= 1; state <= TX_BIT1; bit_cnt <= 7; end
                        end else begin
                            // Data was ACKed
                            state <= STOP1;
                        end
                    end

                    // Receive 8 bits (Read Operation)
                    RX_BIT1: begin sda_dir <= 0; i2c_scl <= 0; state <= RX_BIT2; end
                    RX_BIT2: begin i2c_scl <= 1; rx_data[bit_cnt] <= i2c_sda; state <= RX_BIT3; end
                    RX_BIT3: begin
                        i2c_scl <= 0;
                        if (bit_cnt == 0) state <= TX_ACK1;
                        else begin bit_cnt <= bit_cnt - 1; state <= RX_BIT1; end
                    end

                    // Transmit Master NACK (End of Read)
                    TX_ACK1: begin sda_dir <= 1; sda_out <= 1; i2c_scl <= 0; state <= TX_ACK2; end
                    TX_ACK2: begin i2c_scl <= 1; state <= TX_ACK3; end
                    TX_ACK3: begin
                        i2c_scl <= 0;
                        data_out_to_spi <= rx_data;
                        data_ready <= 1;
                        state <= STOP1;
                    end

                    // STOP condition
                    STOP1: begin sda_dir <= 1; sda_out <= 0; i2c_scl <= 0; state <= STOP2; end
                    STOP2: begin sda_dir <= 1; sda_out <= 0; i2c_scl <= 1; state <= STOP3; end
                    STOP3: begin sda_dir <= 1; sda_out <= 1; i2c_scl <= 1; state <= IDLE; end
                endcase
            end
        end
    end
endmodule

`timescale 1ns / 1ps

