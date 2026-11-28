// Testbench for password_lock_top: correct-OTP and wrong-OTP flows

`timescale 1ns / 1ps

module tb_password_lock_top;

    // --- Clock & Timing Parameters ---
    localparam CLK_PERIOD = 20; // 50 MHz clock
    localparam UART_CLKS_PER_BIT = 5208;
    localparam UART_BIT_PERIOD = (UART_CLKS_PER_BIT * CLK_PERIOD);
    
    // --- Testbench Registers (Inputs to DUT) ---
    reg CLOCK_50;
    reg [1:0] KEY;
    reg fpga_rx;

    // --- Testbench Wires (Outputs from DUT) ---
    wire fpga_tx;
    wire [9:0] LEDR;
    wire [7:0] LEDG;
    wire [6:0] HEX0, HEX1, HEX2, HEX3;
    
    // --- Testbench Registers for Test Logic ---
    reg [15:0] correct_otp;
    reg [15:0] wrong_otp;

    // --- Instantiate the Device Under Test (DUT) ---
    password_lock_top dut (
        .CLOCK_50(CLOCK_50),
        .KEY(KEY),
        .fpga_rx(fpga_rx),
        .fpga_tx(fpga_tx),
        .LEDR(LEDR),
        .LEDG(LEDG),
        .HEX0(HEX0),
        .HEX1(HEX1),
        .HEX2(HEX2),
        .HEX3(HEX3)
    );

    // ========================================================
    // Clock Generator
    // ========================================================
    initial CLOCK_50 = 0;
    always #(CLK_PERIOD / 2) CLOCK_50 = ~CLOCK_50;

    // ========================================================
    // Helper Tasks and Functions
    // ========================================================

    // Task to simulate pressing a key
    task press_key;
        input [1:0] key_index_vec;
        begin
            KEY = key_index_vec;
            #(2000 * CLK_PERIOD); // hold the button
            KEY = 2'b11; // Release keys
            #(1000 * CLK_PERIOD);
        end
    endtask

    // Task to send one byte serially
    task send_serial_byte;
        input [7:0] byte_to_send;
        
        integer i; 

        begin
            // Start Bit
            fpga_rx = 1'b0;
            #(UART_BIT_PERIOD);

            // 8 Data Bits (LSB first)
            for (i = 0; i < 8; i = i + 1) begin
                fpga_rx = byte_to_send[i];
                #(UART_BIT_PERIOD);
            end

            // Stop Bit
            fpga_rx = 1'b1;
            #(UART_BIT_PERIOD);
        end
    endtask

    // Function to convert 4-bit bin to ASCII hex
    function [7:0] bin_to_ascii_hex;
        input [3:0] nibble;
        begin
            if (nibble < 10)
                bin_to_ascii_hex = nibble + 8'h30; // '0'...'9'
            else
                bin_to_ascii_hex = nibble - 10 + 8'h41; // 'A'...'F'
        end
    endfunction


    // ========================================================
    // Main Test Scenario
    // ========================================================
    initial begin
        
        $display("--- Testbench Started ---");
        
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_password_lock_top);

        // --- Initialize Inputs ---
        KEY = 2'b11;
        fpga_rx = 1'b1;
        
        #(100 * CLK_PERIOD);

        // --- TEST 1: CORRECT OTP ---
        $display("[%0t ns] TEST 1: Simulating CORRECT OTP flow.", $time);
        
        press_key(2'b10); // Reset
        press_key(2'b01); // Request OTP
        
        wait(dut.state == 4'd10); // Wait for S_WAIT_INPUT
        $display("[%0t ns] FPGA is in S_WAIT_INPUT. Ready to receive.", $time);
        
        correct_otp = dut.stored_otp;
        $display("[%0t ns] Cheated and found stored OTP: %h", $time, correct_otp);
        
        $display("[%0t ns] Sending correct OTP back...", $time);
        @(posedge CLOCK_50);
        send_serial_byte(bin_to_ascii_hex(correct_otp[15:12]));
        send_serial_byte(bin_to_ascii_hex(correct_otp[11:8]));
        send_serial_byte(bin_to_ascii_hex(correct_otp[7:4]));
        send_serial_byte(bin_to_ascii_hex(correct_otp[3:0]));
        
        wait(dut.state == 4'd11); // Wait for S_UNLOCKED
        $display("[%0t ns] *** TEST 1 (Correct OTP) PASSED! *** State is S_UNLOCKED.", $time);
        
        wait(dut.state == 4'd0); // Wait for S_IDLE
        #(50 * 1_000_000); 


        // --- TEST 2: INCORRECT OTP ---
        $display("[%0t ns] TEST 2: Simulating INCORRECT OTP flow.", $time);
        
        press_key(2'b01); // Request OTP

        wait(dut.state == 4'd10); // Wait for S_WAIT_INPUT
        
        correct_otp = dut.stored_otp;
        wrong_otp = correct_otp + 1; 
        $display("[%0t ns] Stored OTP is %h. Sending %h instead.", $time, correct_otp, wrong_otp);
        
        $display("[%0t ns] Sending incorrect OTP back...", $time);
        @(posedge CLOCK_50);
        send_serial_byte(bin_to_ascii_hex(wrong_otp[15:12]));
        send_serial_byte(bin_to_ascii_hex(wrong_otp[11:8]));
        send_serial_byte(bin_to_ascii_hex(wrong_otp[7:4]));
        send_serial_byte(bin_to_ascii_hex(wrong_otp[3:0]));

        wait(dut.state == 4'd12); // Wait for S_DENIED
        $display("[%0t ns] *** TEST 2 (Incorrect OTP) PASSED! *** State is S_DENIED.", $time);

        wait(dut.state == 4'd0); // Wait for S_IDLE
        
        $display("[%0t ns] --- All Tests Completed Successfully ---", $time);
        $finish;
    end

endmodule
