AES128_Encrypt_W
================

This folder contains the FPGA-oriented AES-128 encryption design. The
encryption core is byte-serial and time-shares one S-box to reduce resource
usage on the XC3S50.

Simulation
----------

Run these commands from this folder:

    iverilog -g2012 -s aes128_encrypt_iterative_tb -o aes128_encrypt_iterative_sim Common\*.v aes128_encrypt_iterative.v aes128_encrypt_iterative_tb.v
    vvp .\aes128_encrypt_iterative_sim

  The testbench uses the FIPS-197 AES-128 known-answer vector.

Xilinx ISE
----------

Create the Xilinx ISE project in the VirtualBox shared folder as
`AES128_Encrypt_VB`, using `aes128_fpga_top` as the implementation top.
Add the Verilog files in this folder and the `Common` folder to that project.
The target device is `xc3s50-4-pq208`; verify that it matches the actual FPGA.

The trainer-board wrapper in `aes128_fpga_top.v` targets the supplied
`XC3S50-4PQ208C` board and uses the 10 MHz clock on P79. The first four
keypad lines (PB1-PB4) are treated as active-low row outputs and the last
four lines (PB5-PB8) as active-low column inputs. This row/column split must
match the board wiring. The current hardware wrapper is encryption-only to
fit the XC3S50 resource limits.

Wrapper input protocol:

* enter 32 hexadecimal digits for the 128-bit data block;
* enter 32 hexadecimal digits for the 128-bit key;
* press keypad value `E` to encrypt;
* the LCD shows the plaintext while it is entered, the key while it is
  entered, then the 32 ciphertext hexadecimal digits after encryption.
  Press keypad value `F` in the ready or completed state to start over.

The hardware wrapper stores keypad input directly in the AES core's state and
key registers to reduce FPGA logic usage. The original plaintext and key are
not retained after encryption; only the ciphertext is displayed when done.

The wrapper has no separate user reset input; pressing the board PROG button
reconfigures the FPGA and restarts the design. The LCD uses 4-bit mode:
RS=P10, RW=P11, E=P12, D4=P13, D5=P15, D6=P16, and D7=P18.

The supplied UCF targets the trainer-board keypad, LCD, and 10 MHz clock.
Verify the pin assignments against the board schematic before programming.
The AES core interface is:

* assert `start` for one clock while `busy` is low;
* encryption takes 210 clocks after the start-accepting edge (21 clocks per
  round: 16 SubBytes, 4 key-schedule bytes, and 1 round commit);
* `done` pulses for one clock and the result is available on `ciphertext`.
