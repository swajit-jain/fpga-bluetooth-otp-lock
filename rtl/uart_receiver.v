// UART receiver, 8N1, samples each bit at its midpoint
module uart_receiver (
    input wire clk,
    input wire serial_in,
    output reg [7:0] data_out,
    output reg data_ready
);
    parameter CLKS_PER_BIT = 5208; // 50,000,000 / 9600
    parameter [2:0] S_IDLE       = 3'b000;
    parameter [2:0] S_START_BIT  = 3'b001;
    parameter [2:0] S_RX_DATA    = 3'b010;
    parameter [2:0] S_STOP_BIT   = 3'b011;
    parameter [2:0] S_CLEANUP    = 3'b100;

    reg [2:0] state = S_IDLE;
    reg [12:0] clk_counter = 0;
    reg [2:0]  bit_index   = 0;
    reg [7:0]  rx_buffer   = 0;

    always @(posedge clk) begin
        if (state != S_CLEANUP) data_ready <= 0;
        case (state)
            S_IDLE: if (serial_in == 0) begin state <= S_START_BIT; clk_counter <= 0; end
            S_START_BIT: begin
                if (clk_counter == (CLKS_PER_BIT / 2) - 1) begin 
                    if (serial_in == 0) begin state <= S_RX_DATA; clk_counter <= 0; bit_index <= 0; rx_buffer <= 0; end
                    else state <= S_IDLE;
                end else clk_counter <= clk_counter + 1;
            end
            S_RX_DATA: begin
                if (clk_counter == CLKS_PER_BIT - 1) begin
                    clk_counter <= 0;
                    rx_buffer <= {serial_in, rx_buffer[7:1]};
                    if (bit_index == 7) state <= S_STOP_BIT;
                    else bit_index <= bit_index + 1;
                end else clk_counter <= clk_counter + 1;
            end
            S_STOP_BIT: begin
                if (clk_counter == CLKS_PER_BIT - 1) state <= S_CLEANUP;
                else clk_counter <= clk_counter + 1;
            end
            S_CLEANUP: begin data_out <= rx_buffer; data_ready <= 1; state <= S_IDLE; end
            default: state <= S_IDLE;
        endcase
    end
endmodule
