# Main FSM (`password_lock_top.v`)

The top-level module `password_lock_top.v` is controlled by one finite state machine with 13 states. It runs on the 50 MHz board clock and moves through the states in this order:

![FSM state diagram](images/fsm.svg)

Pressing **KEY[0]** returns the FSM to `S_IDLE` from any state.

## Summary

| # | State | What it does | Leaves when | Next state |
|---|---|---|---|---|
| 0 | `S_IDLE` | Locked. Red LEDs on, displays show `FFFF`. | `KEY[1]` is pressed | `S_LATCH_OTP` |
| 1 | `S_LATCH_OTP` | Saves the current LFSR value as the OTP. | Immediately (1 clock cycle) | `S_SEND_CHAR_1` |
| 2, 4, 6, 8 | `S_SEND_CHAR_1` to `_4` | Starts sending one OTP character. | Immediately (1 clock cycle) | Matching `S_WAIT_TX_n` |
| 3, 5, 7, 9 | `S_WAIT_TX_1` to `_4` | Waits for that character to finish sending. | Transmitter idle, plus a 10-cycle gap | Next `S_SEND_CHAR_n`, or `S_WAIT_INPUT` after the 4th |
| 10 | `S_WAIT_INPUT` | Collects the 4 digits typed on the phone. Displays show `0000`. | The 4th valid digit arrives | `S_UNLOCKED` or `S_DENIED` |
| 11 | `S_UNLOCKED` | Green LEDs on. | 1 second has passed | `S_IDLE` |
| 12 | `S_DENIED` | All red LEDs on. | 1 second has passed | `S_IDLE` |

## The states in detail

### `S_IDLE` (0): locked, waiting for a request

This is the resting state and the state after reset.

- **LEDs:** red LEDs `LEDR[9:8]` and `LEDR[5:0]` on, green LEDs off. `LEDR[7]` and `LEDR[6]` are debug lights showing the transmitter's busy flag and the receiver's data-ready flag.
- **Displays:** `FFFF`.
- Clears the digit counter (`key_count`) and the entered code (`entered_code`), ready for a new attempt.
- **Leaves when** `KEY[1]` is pressed. `debouncer.v` turns the button press into a single one-clock pulse (`key1_pressed`), so one press starts exactly one OTP.

### `S_LATCH_OTP` (1): pick the OTP

- Copies the 16-bit output of `lfsr_otp_gen.v` into `stored_otp`. The LFSR changes on every clock cycle, so the value depends on the exact moment the button was pressed.
- Clears the transmit gap counter (`tx_delay_counter`).
- **Lasts one clock cycle**, then goes to `S_SEND_CHAR_1`.

### `S_SEND_CHAR_1` to `S_SEND_CHAR_4` (2, 4, 6, 8): send one character

The 16-bit OTP is sent as 4 hex characters, most significant first:

| State | OTP bits sent | Example for OTP `3A7F` |
|---|---|---|
| `S_SEND_CHAR_1` | `[15:12]` | `3` |
| `S_SEND_CHAR_2` | `[11:8]` | `A` |
| `S_SEND_CHAR_3` | `[7:4]` | `7` |
| `S_SEND_CHAR_4` | `[3:0]` | `F` |

Each of these states:

- Converts the 4-bit value to its ASCII character (`0`-`9` or `A`-`F`) with the `bin_to_ascii_hex` function, and puts it on `tx_byte_to_send`.
- Raises `tx_start_strobe` for exactly one clock cycle, which tells `uart_transmitter.v` to start sending.
- Clears `tx_delay_counter`.
- **Lasts one clock cycle**, then goes to the matching `S_WAIT_TX_n`.

### `S_WAIT_TX_1` to `S_WAIT_TX_4` (3, 5, 7, 9): wait for the character to go out

At 9600 baud, one character (start bit, 8 data bits, stop bit) takes 10 x 5208 clock cycles, about 1.04 ms. These states wait for that to finish.

- While the transmitter is busy (`tx_busy` high), the state just waits.
- While the transmitter is idle, `tx_delay_counter` counts up. Once it reaches 10, the FSM moves on: to the next `S_SEND_CHAR_n`, or after the 4th character to `S_WAIT_INPUT`.

**Why the 10-cycle count is needed.** The transmitter raises `tx_busy` a couple of clock cycles *after* the start strobe. Without the count, the FSM would see `tx_busy` still low on its first cycle here, decide the character was already sent, and skip ahead, interrupting the transmission. In testing, only 2 of the 4 characters reached the phone. Counting 10 idle cycles first gives `tx_busy` time to rise, so the FSM only moves on once the character has really finished.

### `S_WAIT_INPUT` (10): collect the typed code

- **LEDs:** alternating red (`LEDR = 10'b1010101010`) and green (`LEDG = 8'b01010101`) pattern, showing the board is waiting for the code.
- **Displays:** show `entered_code`, which starts at `0000`.
- Each time `uart_receiver.v` delivers a byte (`rx_ready` pulse), the `ascii_hex_to_bin` function converts it to a 4-bit value:
  - `0`-`9`, `A`-`F` and `a`-`f` are accepted, so input is not case-sensitive.
  - Any other character, such as the carriage return or newline a terminal app adds at the end of a line, is ignored.
- Each valid digit is shifted into `entered_code` from the right, and `key_count` goes up by one.
- On the **4th valid digit**, the FSM compares the full code with `stored_otp`:
  - match: go to `S_UNLOCKED`
  - no match: go to `S_DENIED`

  The comparison uses the incoming digit directly (`{entered_code[11:0], received_nibble}`) instead of waiting a cycle for `entered_code` to update.
- **No timeout:** the FSM stays here until 4 digits arrive or `KEY[0]` is pressed.

The phone app sends all 4 characters together, about 1 ms apart, so this state normally lasts only a few milliseconds after you press send. That is why the displays appear to go straight from `0000` back to `FFFF`.

### `S_UNLOCKED` (11): access granted

- **LEDs:** all red off, all 8 green LEDs on.
- **Displays:** `FFFF`.
- `reset_timer` counts clock cycles. At 50,000,000 (1 second) it is cleared and the FSM returns to `S_IDLE`.

### `S_DENIED` (12): access denied

- **LEDs:** all 10 red LEDs on, green off.
- **Displays:** `FFFF`.
- Same 1-second timer as `S_UNLOCKED`, then back to `S_IDLE`.

## Reset and unused codes

- **Reset (`KEY[0]`):** the button is passed through two flip-flops in `password_lock_top.v` to line it up with the clock (`nreset`). While it is held, the FSM goes to `S_IDLE` and the LEDs, entered code, digit counter and timers are cleared.
- **Unused state codes:** the state register is 4 bits wide, so codes 13-15 exist but are never used. If the FSM ever reached one of them, the `default` branch sends it back to `S_IDLE`.
