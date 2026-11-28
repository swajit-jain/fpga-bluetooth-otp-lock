// 16-bit LFSR, advanced every clock; sampled to produce the OTP
module lfsr_otp_gen (
    input wire clk,
    output wire [15:0] lfsr_out
);
    reg [15:0] lfsr_reg = 16'hACE1; // Non-zero start seed
    
    // Feedback taps 16, 14, 13, 11 (maximal-length sequence)
    wire new_bit = lfsr_reg[15] ^ lfsr_reg[13] ^ lfsr_reg[12] ^ lfsr_reg[10];
    
    always @(posedge clk) begin
        lfsr_reg <= {lfsr_reg[14:0], new_bit};
    end
    
    assign lfsr_out = lfsr_reg;
endmodule
