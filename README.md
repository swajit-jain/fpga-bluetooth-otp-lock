# FPGA Bluetooth OTP Lock

A password lock built on an FPGA that sends a one-time password (OTP) to a smartphone over Bluetooth. Press a button on the board, the OTP arrives on your phone, type it back, and the lock opens.

Written in Verilog, built with Intel Quartus Prime for the Terasic **DE2-115** board (Cyclone IV E, EP4CE115F29C7), and tested with ModelSim and on real hardware using an **HC-05** Bluetooth module.

## How it works

1. **Idle (locked):** the red LEDs are on and the 7-segment displays show `FFFF`.
2. **Request an OTP:** press `KEY[1]`. The FPGA takes a 16-bit random number and sends it to the phone as 4 hex characters (for example `3A7F`).
3. **Enter the OTP:** type the 4 characters into a Bluetooth serial terminal app on the phone and send them. While the board waits for the code, the 7-segment displays show `0000`. Input is not case-sensitive.
4. **Result:**
   - Correct OTP: the red LEDs turn off and **all green LEDs light up** (unlocked).
   - Wrong OTP: all red LEDs light up (denied).
   - After about 1 second the lock returns to idle and a new OTP can be requested.
5. **Reset:** press `KEY[0]` at any time to return to idle.

The OTP comes from a 16-bit LFSR that advances on every clock cycle (50 million times a second), so the moment you press the button decides the value.

## Architecture

![Block diagram](images/architecture.svg)

| Module | File | Role |
|---|---|---|
| `password_lock_top` | [rtl/password_lock_top.v](rtl/password_lock_top.v) | Top level. 13-state FSM: idle, latch OTP, send 4 characters, wait for input, unlocked, denied ([every state explained](FSM.md)). Converts between 4-bit values and ASCII hex. |
| `uart_transmitter` | [rtl/uart_transmitter.v](rtl/uart_transmitter.v) | UART TX, 9600 baud, 8N1 |
| `uart_receiver` | [rtl/uart_receiver.v](rtl/uart_receiver.v) | UART RX, 9600 baud, 8N1, samples mid-bit |
| `lfsr_otp_gen` | [rtl/lfsr_otp_gen.v](rtl/lfsr_otp_gen.v) | 16-bit Fibonacci LFSR (taps 16, 14, 13, 11) |
| `debouncer` | [rtl/debouncer.v](rtl/debouncer.v) | Debounces `KEY[1]` and outputs a single pulse per press |
| `hex_display` | [rtl/hex_display.v](rtl/hex_display.v) | 4-bit to 7-segment decoder (0-9, A-F) |

### Design notes

- **Pacing the transmitter.** The FSM waits a few clock cycles after each character before checking whether the transmitter is free. Without this wait, the FSM checks the transmitter's busy flag before it has risen and skips ahead, and only 2 of the 4 OTP characters reach the phone.
- **Code check on the last digit.** The entered code is compared as soon as the 4th character arrives, using the incoming digit directly instead of waiting a cycle for the register to update.
- **Debug LEDs.** In idle, `LEDR[7]` and `LEDR[6]` show the UART transmitter busy flag and the receiver data-ready flag, which helped when testing the Bluetooth link on the board.

## Results

**FPGA resource use** (Quartus Prime Lite, full compile, [fit summary](quartus/password_lock_top.fit.summary)):

| Resource | Used |
|---|---|
| Logic elements | 443 / 114,480 (< 1 %) |
| Registers | 209 |
| Pins | 51 / 529 (10 %) |

**Simulation** (ModelSim, [tb/tb_password_lock_top.v](tb/tb_password_lock_top.v)):

- Test 1: requests an OTP, checks that all 4 characters are transmitted, sends the correct OTP back over UART, and expects the unlocked state. **Passed.**
- Test 2: sends a wrong OTP and expects the denied state. **Passed.**

**Hardware:** tested on a DE2-115 board with an HC-05 module and an Android phone running a Bluetooth serial terminal app.

## Repository layout

```
FSM.md     Every state of the main FSM explained
images/    Block and state diagrams
rtl/       Verilog design files
tb/        ModelSim testbench
quartus/   Quartus project (.qpf), settings with pin assignments (.qsf), DE2-115 pin list, fit summary
modelsim/  ModelSim project file
```

## Running it

### Hardware setup

| HC-05 | DE2-115 |
|---|---|
| VCC | 3.3 V |
| GND | GND |
| TX | GPIO[0] (`fpga_rx`, pin AB22) |
| RX | GPIO[1] (`fpga_tx`, pin AC15) |

### Build and program (Quartus Prime)

1. Open `quartus/password_lock_top.qpf`. The source files and all pin assignments are already set in the `.qsf`.
2. Run **Compile Design**.
3. Program the board with the generated `.sof` using the Programmer.
4. Pair your phone with the HC-05, connect to it from a Bluetooth serial terminal app (9600 baud), and press `KEY[1]`.

### Simulate (ModelSim)

Open `modelsim/Lock_System.mpf`, run **Compile All**, then simulate `tb_password_lock_top`. The testbench prints each step and reports whether both tests passed.

The design uses real board timings (a 1-second timeout of 50,000,000 cycles), so a full run takes a few minutes. The testbench writes a VCD waveform of every signal, which gets large. Comment out the `$dumpvars` line if you don't need it.

## License

[MIT](LICENSE)
