// Push-button debouncer: emits a single clock pulse per press
module debouncer (
    input wire clk,
    input wire button_in, // Active-low button
    output reg pulse_out  // Single clock pulse on press
);
    reg [19:0] counter = 0;
    reg state_reg = 1'b1;
    reg state_sync = 1'b1;
    
    localparam [19:0] DEBOUNCE_TIME = 20'd1000; // cycles the input must stay stable (20 us at 50 MHz)
    
    always @(posedge clk) begin
        pulse_out <= 1'b0; // Default to no pulse
        state_sync <= button_in;
        
        if (state_sync == state_reg) begin
            counter <= 0; // Reset timer if state is stable
        end else begin
            counter <= counter + 1;
            if (counter == DEBOUNCE_TIME) begin
                state_reg <= state_sync; // Valid new state
                counter <= 0;
                
                // If the new valid state is 'pressed' (0)
                if (state_reg == 1'b0) begin 
                    pulse_out <= 1'b1; // Fire the single pulse
                end
            end
        end
    end
endmodule
