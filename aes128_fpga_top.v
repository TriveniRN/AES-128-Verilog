`timescale 1ns/1ps

// =============================================================================
// Area-optimized top module for Spartan-3 XC3S50
// - Reuses the AES core's state and key registers for keypad entry
// - 5-bit counters track the 32 hexadecimal input digits
// - 16x2 Character LCD in 4-bit mode (Line 1: 16 chars, Line 2: 16 chars)
// - 4x4 Matrix Keypad with hardware debounce
// =============================================================================

module aes128_fpga_top (
    input  wire       clk_10mhz,
    // 4x4 Matrix Keypad (CN10 / Header)
    output wire [3:0] key_row,
    input  wire [3:0] key_col,
    // 16x2 Character LCD in 4-bit mode (CN9 Header)
    output wire       lcd_rs,
    output wire       lcd_rw,
    output wire       lcd_e,
    output wire [3:0] lcd_data
);
    // Power-on reset generator (64 clocks = 6.4 us @ 10 MHz)
    reg [5:0] rst_cnt = 6'd0;
    wire reset = (rst_cnt != 6'd63);
    always @(posedge clk_10mhz) begin
        if (rst_cnt != 6'd63)
            rst_cnt <= rst_cnt + 1'b1;
    end

    // Keypad scanner
    wire       key_valid;
    wire [3:0] key_value;

    keypad_scanner u_keypad (
        .clk(clk_10mhz),
        .reset(reset),
        .key_row(key_row),
        .key_col(key_col),
        .key_valid(key_valid),
        .key_value(key_value)
    );

    reg         encrypt_start;
    wire [127:0] ciphertext;
    wire [127:0] key_state;
    wire        encrypt_busy;
    wire        encrypt_done;

    // State machine
    localparam S_PT_ENTRY   = 3'd0; // Entering 32 hex digits of Plaintext
    localparam S_KEY_ENTRY  = 3'd1; // Entering 32 hex digits of Key
    localparam S_READY      = 3'd2; // Ready to encrypt (Press [E])
    localparam S_ENCRYPTING = 3'd3; // AES Core executing
    localparam S_DONE       = 3'd4; // Completed, displaying results

    reg [2:0] state;
    reg [4:0] pt_cnt;
    reg [4:0] key_cnt;
    wire load_state_digit = (state == S_PT_ENTRY) && key_valid;
    wire load_key_digit = (state == S_KEY_ENTRY) && key_valid;
    wire clear_input = key_valid && key_value == 4'hF &&
                       (state == S_READY || state == S_DONE);
    wire [3:0] input_digit = key_value;

    aes128_encrypt_iterative u_aes (
        .clk(clk_10mhz),
        .reset(reset),
        .start(encrypt_start),
        .plaintext(128'd0),
        .key(128'd0),
        .load_state_digit(load_state_digit),
        .load_key_digit(load_key_digit),
        .input_digit(input_digit),
        .clear_input(clear_input),
        .start_from_loaded(1'b1),
        .ciphertext(ciphertext),
        .key_state(key_state),
        .busy(encrypt_busy),
        .done(encrypt_done)
    );

    // -------------------------------------------------------------------------
    // Ultracompact Byte-Level Nibble Selector (Eliminates Range Errors!)
    // -------------------------------------------------------------------------
    wire [4:0] char_index;

    // Show the key while it is being entered; otherwise show the state/ciphertext.
    reg [7:0] active_byte;
    always @* begin
        if (state == S_KEY_ENTRY || state == S_READY) begin
            case (char_index[4:1])
                4'd0:  active_byte = key_state[127:120];
                4'd1:  active_byte = key_state[119:112];
                4'd2:  active_byte = key_state[111:104];
                4'd3:  active_byte = key_state[103:96];
                4'd4:  active_byte = key_state[95:88];
                4'd5:  active_byte = key_state[87:80];
                4'd6:  active_byte = key_state[79:72];
                4'd7:  active_byte = key_state[71:64];
                4'd8:  active_byte = key_state[63:56];
                4'd9:  active_byte = key_state[55:48];
                4'd10: active_byte = key_state[47:40];
                4'd11: active_byte = key_state[39:32];
                4'd12: active_byte = key_state[31:24];
                4'd13: active_byte = key_state[23:16];
                4'd14: active_byte = key_state[15:8];
                default: active_byte = key_state[7:0];
            endcase
        end else begin
            case (char_index[4:1])
                4'd0:  active_byte = ciphertext[127:120];
                4'd1:  active_byte = ciphertext[119:112];
                4'd2:  active_byte = ciphertext[111:104];
                4'd3:  active_byte = ciphertext[103:96];
                4'd4:  active_byte = ciphertext[95:88];
                4'd5:  active_byte = ciphertext[87:80];
                4'd6:  active_byte = ciphertext[79:72];
                4'd7:  active_byte = ciphertext[71:64];
                4'd8:  active_byte = ciphertext[63:56];
                4'd9:  active_byte = ciphertext[55:48];
                4'd10: active_byte = ciphertext[47:40];
                4'd11: active_byte = ciphertext[39:32];
                4'd12: active_byte = ciphertext[31:24];
                4'd13: active_byte = ciphertext[23:16];
                4'd14: active_byte = ciphertext[15:8];
                default: active_byte = ciphertext[7:0];
            endcase
        end
    end

    // Select high or low nibble based on char_index[0] (only 4 bits wide!)
    wire [3:0] active_nibble = (!char_index[0]) ? active_byte[7:4] : active_byte[3:0];

    // Compact Hex to ASCII conversion (only 4 LUTs)
    reg [7:0] char_ascii;
    always @* begin
        case (active_nibble)
            4'h0: char_ascii = 8'h30;
            4'h1: char_ascii = 8'h31;
            4'h2: char_ascii = 8'h32;
            4'h3: char_ascii = 8'h33;
            4'h4: char_ascii = 8'h34;
            4'h5: char_ascii = 8'h35;
            4'h6: char_ascii = 8'h36;
            4'h7: char_ascii = 8'h37;
            4'h8: char_ascii = 8'h38;
            4'h9: char_ascii = 8'h39;
            4'hA: char_ascii = 8'h41;
            4'hB: char_ascii = 8'h42;
            4'hC: char_ascii = 8'h43;
            4'hD: char_ascii = 8'h44;
            4'hE: char_ascii = 8'h45;
            default: char_ascii = 8'h46;
        endcase
    end

    wire lcd_frame_done;

    lcd_controller u_lcd (
        .clk(clk_10mhz),
        .reset(reset),
        .char_index(char_index),
        .char_ascii(char_ascii),
        .frame_done(lcd_frame_done),
        .lcd_rs(lcd_rs),
        .lcd_rw(lcd_rw),
        .lcd_e(lcd_e),
        .lcd_data(lcd_data)
    );

    // Sequential controller
    always @(posedge clk_10mhz) begin
        encrypt_start <= 1'b0;

        if (reset) begin
            state        <= S_PT_ENTRY;
            pt_cnt       <= 5'd0;
            key_cnt      <= 5'd0;
        end else begin
            case (state)
                // 1. Enter 32 Plaintext digits (MSB to LSB shift)
                S_PT_ENTRY: begin
                    if (key_valid) begin
                        if (pt_cnt == 5'd31) begin
                            pt_cnt <= 5'd0;
                            state  <= S_KEY_ENTRY; // Advance to Key entry
                        end else begin
                            pt_cnt <= pt_cnt + 1'b1;
                        end
                    end
                end

                // 2. Enter 32 Key digits (MSB to LSB shift)
                S_KEY_ENTRY: begin
                    if (key_valid) begin
                        if (key_cnt == 5'd31) begin
                            key_cnt <= 5'd0;
                            state   <= S_READY; // Ready to encrypt
                        end else begin
                            key_cnt <= key_cnt + 1'b1;
                        end
                    end
                end

                // 3. Ready: Press [E] to start AES
                S_READY: begin
                    if (key_valid && key_value == 4'hE) begin
                        encrypt_start <= 1'b1;
                        state         <= S_ENCRYPTING;
                    end else if (key_valid && key_value == 4'hF) begin
                        pt_cnt  <= 5'd0;
                        key_cnt <= 5'd0;
                        state   <= S_PT_ENTRY;
                    end
                end

                // 4. AES Encryption (21.4 microseconds @ 10 MHz)
                S_ENCRYPTING: begin
                    if (encrypt_done) begin
                        state    <= S_DONE;
                    end
                end

                // 5. Done: Results on 16x2 LCD
                S_DONE: begin
                    if (key_valid) begin
                        if (key_value == 4'hF) begin
                            pt_cnt  <= 5'd0;
                            key_cnt <= 5'd0;
                            state   <= S_PT_ENTRY;
                        end
                    end
                end

                default: state <= S_PT_ENTRY;
            endcase
        end
    end

endmodule