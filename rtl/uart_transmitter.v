// UART transmitter, 8N1
module uart_transmitter (
    input wire clk,
    input wire [7:0] data_in,     // Byte to send
    input wire send_data,       // Strobe to start sending
    output reg serial_out,      // The 'fpga_tx' pin
    output reg tx_busy          // High while sending
);

    parameter CLKS_PER_BIT = 5208; // 50,000,000 / 9600
    
    parameter [2:0] S_IDLE      = 3'b000;
    parameter [2:0] S_START_BIT = 3'b001;
    parameter [2:0] S_TX_DATA   = 3'b010;
    parameter [2:0] S_STOP_BIT  = 3'b011;

    reg [2:0] state = S_IDLE;
    reg [12:0] clk_counter = 0;
    reg [2:0] bit_index = 0;
    reg [7:0] tx_buffer = 0;

    always @(posedge clk) begin
        case (state)
            S_IDLE: begin
                serial_out <= 1'b1; // Line idle high
                tx_busy <= 1'b0;
                clk_counter <= 0;
                if (send_data) begin
                    tx_buffer <= data_in;
                    tx_busy <= 1'b1;
                    state <= S_START_BIT;
                end
            end
            
            S_START_BIT: begin
                serial_out <= 1'b0; // Send start bit
                if (clk_counter == CLKS_PER_BIT - 1) begin
                    clk_counter <= 0;
                    bit_index <= 0;
                    state <= S_TX_DATA;
                end else begin
                    clk_counter <= clk_counter + 1;
                end
            end
            
            S_TX_DATA: begin
                serial_out <= tx_buffer[bit_index]; // Send LSB first
                if (clk_counter == CLKS_PER_BIT - 1) begin
                    clk_counter <= 0;
                    if (bit_index == 7) begin
                        state <= S_STOP_BIT;
                    end else begin
                        bit_index <= bit_index + 1;
                    end
                end else begin
                    clk_counter <= clk_counter + 1;
                end
            end
            
            S_STOP_BIT: begin
                serial_out <= 1'b1; // Send stop bit
                if (clk_counter == CLKS_PER_BIT - 1) begin
                    state <= S_IDLE;
                end else begin
                    clk_counter <= clk_counter + 1;
                end
            end
            
            default:
                state <= S_IDLE;
        endcase
    end
endmodule
