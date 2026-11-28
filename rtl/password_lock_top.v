// Top level: Bluetooth OTP lock for the DE2-115 board
// KEY[1] sends a 4-digit hex OTP over UART (HC-05); the user types it back.
module password_lock_top (
    input CLOCK_50,
    input [1:0] KEY,
    input fpga_rx,
    output fpga_tx,
    output reg [9:0] LEDR,
    output reg [7:0] LEDG,
    output [6:0] HEX0, HEX1, HEX2, HEX3
);

    localparam [3:0] 
        S_IDLE = 4'd0,
        S_LATCH_OTP = 4'd1,
        S_SEND_CHAR_1 = 4'd2,
        S_WAIT_TX_1 = 4'd3,
        S_SEND_CHAR_2 = 4'd4,
        S_WAIT_TX_2 = 4'd5,
        S_SEND_CHAR_3 = 4'd6,
        S_WAIT_TX_3 = 4'd7,
        S_SEND_CHAR_4 = 4'd8,
        S_WAIT_TX_4 = 4'd9,
        S_WAIT_INPUT = 4'd10,
        S_UNLOCKED = 4'd11,
        S_DENIED = 4'd12;
        
    reg [3:0] state = S_IDLE;
    reg [15:0] stored_otp;
    reg [15:0] entered_code = 0;
    reg [3:0] key_count = 0;
    reg [27:0] reset_timer = 0;
    reg [7:0] tx_delay_counter = 0; // gap between transmitted characters
    
    wire [15:0] lfsr_out;
    wire key1_pressed;
    
    // Reset synchronization
    reg key0_sync1 = 1'b1;
    reg key0_sync2 = 1'b1;
    always @(posedge CLOCK_50) begin
        key0_sync1 <= KEY[0];
        key0_sync2 <= key0_sync1;
    end
    wire nreset = key0_sync2;
    
    wire [7:0] rx_byte;
    wire rx_ready;
    reg [7:0] tx_byte_to_send;
    reg tx_start_strobe;
    wire tx_busy;

    debouncer otp_key_debounce (
        .clk(CLOCK_50),
        .button_in(KEY[1]),
        .pulse_out(key1_pressed)
    );
    
    lfsr_otp_gen otp_gen (
        .clk(CLOCK_50),
        .lfsr_out(lfsr_out)
    );
    
    uart_receiver my_uart_rx (
        .clk(CLOCK_50),
        .serial_in(fpga_rx),
        .data_out(rx_byte),
        .data_ready(rx_ready)
    );
    
    uart_transmitter my_uart_tx (
        .clk(CLOCK_50),
        .data_in(tx_byte_to_send),
        .send_data(tx_start_strobe),
        .serial_out(fpga_tx),
        .tx_busy(tx_busy)
    );
    
    function [7:0] bin_to_ascii_hex;
        input [3:0] nibble;
        begin
            if (nibble < 10)
                bin_to_ascii_hex = nibble + 8'h30;
            else
                bin_to_ascii_hex = nibble - 10 + 8'h41;
        end
    endfunction
    
    function [4:0] ascii_hex_to_bin;
        input [7:0] ascii;
        begin
            if (ascii >= 8'h30 && ascii <= 8'h39)
                ascii_hex_to_bin = ascii - 8'h30;
            else if (ascii >= 8'h41 && ascii <= 8'h46)
                ascii_hex_to_bin = ascii - 8'h41 + 10;
            else if (ascii >= 8'h61 && ascii <= 8'h66)
                ascii_hex_to_bin = ascii - 8'h61 + 10;
            else
                ascii_hex_to_bin = 5'h1F;
        end
    endfunction
    
    wire [4:0] received_nibble = ascii_hex_to_bin(rx_byte);

    wire [3:0] d0, d1, d2, d3;
    assign {d3, d2, d1, d0} = (state == S_WAIT_INPUT) ? entered_code : 16'hFFFF;

    hex_display h0 (.num(d0), .seg(HEX0));
    hex_display h1 (.num(d1), .seg(HEX1));
    hex_display h2 (.num(d2), .seg(HEX2));
    hex_display h3 (.num(d3), .seg(HEX3));

    always @(posedge CLOCK_50) begin
        tx_start_strobe <= 1'b0;
        
        if (nreset == 1'b0) begin
            state <= S_IDLE;
            LEDG <= 0;
            LEDR <= 0;
            entered_code <= 0;
            key_count <= 0;
            reset_timer <= 0;
            tx_delay_counter <= 0;
        end
        else begin
            case (state)
                
                S_IDLE: begin
                    LEDR[9:8] <= 2'b11;
                    LEDR[7] <= tx_busy;
                    LEDR[6] <= rx_ready;
                    LEDR[5:0] <= 6'b111111;
                    LEDG <= 8'h00;
                    key_count <= 0;
                    entered_code <= 0;
                    
                    if (key1_pressed) begin
                        state <= S_LATCH_OTP;
                    end
                end
                
                S_LATCH_OTP: begin
                    stored_otp <= lfsr_out;
                    tx_delay_counter <= 0;
                    state <= S_SEND_CHAR_1;
                end
                
                // Send the OTP as 4 ASCII hex characters. After each one, wait a few
                // cycles so tx_busy has time to rise before it is checked.
                S_SEND_CHAR_1: begin
                    tx_byte_to_send <= bin_to_ascii_hex(stored_otp[15:12]);
                    tx_start_strobe <= 1'b1;
                    tx_delay_counter <= 0;
                    state <= S_WAIT_TX_1;
                end
                S_WAIT_TX_1: begin
                    if (!tx_busy) begin
                        if (tx_delay_counter >= 10) begin // Wait 10 cycles
                            state <= S_SEND_CHAR_2;
                            tx_delay_counter <= 0;
                        end else begin
                            tx_delay_counter <= tx_delay_counter + 1;
                        end
                    end
                end
                
                S_SEND_CHAR_2: begin
                    tx_byte_to_send <= bin_to_ascii_hex(stored_otp[11:8]);
                    tx_start_strobe <= 1'b1;
                    tx_delay_counter <= 0;
                    state <= S_WAIT_TX_2;
                end
                S_WAIT_TX_2: begin
                    if (!tx_busy) begin
                        if (tx_delay_counter >= 10) begin
                            state <= S_SEND_CHAR_3;
                            tx_delay_counter <= 0;
                        end else begin
                            tx_delay_counter <= tx_delay_counter + 1;
                        end
                    end
                end
                
                S_SEND_CHAR_3: begin
                    tx_byte_to_send <= bin_to_ascii_hex(stored_otp[7:4]);
                    tx_start_strobe <= 1'b1;
                    tx_delay_counter <= 0;
                    state <= S_WAIT_TX_3;
                end
                S_WAIT_TX_3: begin
                    if (!tx_busy) begin
                        if (tx_delay_counter >= 10) begin
                            state <= S_SEND_CHAR_4;
                            tx_delay_counter <= 0;
                        end else begin
                            tx_delay_counter <= tx_delay_counter + 1;
                        end
                    end
                end
                
                S_SEND_CHAR_4: begin
                    tx_byte_to_send <= bin_to_ascii_hex(stored_otp[3:0]);
                    tx_start_strobe <= 1'b1;
                    tx_delay_counter <= 0;
                    state <= S_WAIT_TX_4;
                end
                S_WAIT_TX_4: begin
                    if (!tx_busy) begin
                        if (tx_delay_counter >= 10) begin
                            state <= S_WAIT_INPUT;
                        end else begin
                            tx_delay_counter <= tx_delay_counter + 1;
                        end
                    end
                end
                
                S_WAIT_INPUT: begin
                    LEDR <= 10'h2AA;
                    LEDG <= 8'h55;
                
                    if (rx_ready && received_nibble != 5'h1F) begin
                        entered_code <= {entered_code[11:0], received_nibble[3:0]};
                        key_count <= key_count + 1;
                        
                        if (key_count == 3) begin
                            if ({entered_code[11:0], received_nibble[3:0]} == stored_otp)
                                state <= S_UNLOCKED;
                            else
                                state <= S_DENIED;
                        end
                    end
                end
                
                S_UNLOCKED: begin
                    LEDR <= 10'h000;
                    LEDG <= 8'hFF;
                    reset_timer <= reset_timer + 1;
                    if (reset_timer == 50_000_000) begin
                        state <= S_IDLE;
                        reset_timer <= 0;
                    end
                end
                
                S_DENIED: begin
                    LEDR <= 10'h3FF;
                    LEDG <= 8'h00;
                    reset_timer <= reset_timer + 1;
                    if (reset_timer == 50_000_000) begin
                        state <= S_IDLE;
                        reset_timer <= 0;
                    end
                end
                
                default:
                    state <= S_IDLE;
                    
            endcase
        end
    end
endmodule