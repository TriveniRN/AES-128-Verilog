`timescale 1ns/1ps

// Resource-oriented AES-128 encryptor.
// Single S-box time-shared between SubBytes (16 clocks) and key expansion (4 clocks).
// Uses registered key_g and 2-level parallel MixColumn for sub-6ns timing.
module aes128_encrypt_iterative (
    input  wire         clk,
    input  wire         reset,
    input  wire         start,
    input  wire [127:0] plaintext,
    input  wire [127:0] key,
    output wire [127:0] ciphertext,
    output reg          busy,
    output reg          done
);
    localparam PH_IDLE        = 3'd0;
    localparam PH_SUB_REQ     = 3'd1;
    localparam PH_SUB_CAPTURE = 3'd2;
    localparam PH_KEY_REQ     = 3'd3;
    localparam PH_KEY_CAPTURE = 3'd4;
    localparam PH_MIX         = 3'd5;
    localparam PH_APPLY       = 3'd6;

    reg [2:0]   phase;
    reg [4:0]   byte_count;
    reg [1:0]   key_byte_index;
    reg [1:0]   column_index;
    reg [3:0]   round_number;
    reg [127:0] key_reg;
    reg [127:0] sub_state_reg;
    reg [7:0]   key_temp0;
    reg [7:0]   key_temp1;
    reg [7:0]   key_temp2;
    reg [31:0]  key_g_reg;

    wire [7:0] sbox_address;
    wire [7:0] sbox_value;
    wire [7:0] rcon_value;
    wire [127:0] shifted_state;

    // Direct wiring eliminates separate 128-bit output register
    assign ciphertext = sub_state_reg;

    // Fast 2-level parallel MixColumn: 3-input XORs evaluate in parallel with Galois doubling
    function [31:0] mix_column;
        input [31:0] col;
        reg [7:0] a0, a1, a2, a3;
        reg [7:0] d0, d1, d2, d3;
        begin
            a0 = col[31:24];
            a1 = col[23:16];
            a2 = col[15:8];
            a3 = col[7:0];
            d0 = a0 ^ a1;
            d1 = a1 ^ a2;
            d2 = a2 ^ a3;
            d3 = a3 ^ a0;
            mix_column = {
                (a1 ^ a2 ^ a3) ^ (d0[7] ? ((d0 << 1) ^ 8'h1b) : (d0 << 1)),
                (a0 ^ a2 ^ a3) ^ (d1[7] ? ((d1 << 1) ^ 8'h1b) : (d1 << 1)),
                (a0 ^ a1 ^ a3) ^ (d2[7] ? ((d2 << 1) ^ 8'h1b) : (d2 << 1)),
                (a0 ^ a1 ^ a2) ^ (d3[7] ? ((d3 << 1) ^ 8'h1b) : (d3 << 1))
            };
        end
    endfunction

    // Time-shared single S-box instance (Block RAM mapped)
    sbox shared_sbox (.clk(clk), .address(sbox_address), .value(sbox_value));
    rcon round_constant (.round_number(round_number), .rcon_value(rcon_value));
    shift_rows shift_stage (.state_in(sub_state_reg), .state_out(shifted_state));

    assign sbox_address = ((phase == PH_SUB_REQ) || (phase == PH_SUB_CAPTURE)) ?
                          sub_state_reg[127:120] :
                          (key_byte_index == 2'd0) ? key_reg[23:16] :
                          (key_byte_index == 2'd1) ? key_reg[15:8]  :
                          (key_byte_index == 2'd2) ? key_reg[7:0]   :
                                                     key_reg[31:24];

    // High-speed AddRoundKey: key_g_reg is pre-registered, eliminating the S-Box/Rcon critical path
    wire [31:0] apply_key_operand = (column_index == 2'd0) ? key_g_reg : key_reg[31:0];
    wire [31:0] next_key_word     = key_reg[127:96] ^ apply_key_operand;
    wire [31:0] next_state_word   = sub_state_reg[127:96] ^ next_key_word;
    wire [31:0] next_col_in       = (phase == PH_MIX) ? mix_column(sub_state_reg[127:96]) : next_state_word;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            phase          <= PH_IDLE;
            byte_count     <= 5'd0;
            key_byte_index <= 2'd0;
            column_index   <= 2'd0;
            round_number   <= 4'd0;
            key_reg        <= 128'd0;
            sub_state_reg  <= 128'd0;
            key_temp0      <= 8'd0;
            key_temp1      <= 8'd0;
            key_temp2      <= 8'd0;
            key_g_reg      <= 32'd0;
            busy           <= 1'b0;
            done           <= 1'b0;
        end else begin
            done <= 1'b0;
            case (phase)
                PH_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        sub_state_reg <= plaintext ^ key;
                        key_reg      <= key;
                        round_number <= 4'd1;
                        byte_count   <= 5'd0;
                        busy         <= 1'b1;
                        phase        <= PH_SUB_REQ;
                    end
                end

                PH_SUB_REQ: begin
                    phase <= PH_SUB_CAPTURE;
                end

                PH_SUB_CAPTURE: begin
                    sub_state_reg <= {sub_state_reg[119:0], sbox_value};
                    if (byte_count == 5'd15) begin
                        key_byte_index <= 2'd0;
                        column_index   <= 2'd0;
                        phase          <= PH_KEY_REQ;
                    end else begin
                        byte_count <= byte_count + 1'b1;
                        phase      <= PH_SUB_REQ;
                    end
                end

                PH_KEY_REQ: begin
                    phase <= PH_KEY_CAPTURE;
                end

                PH_KEY_CAPTURE: begin
                    case (key_byte_index)
                        2'd0: key_temp0 <= sbox_value;
                        2'd1: key_temp1 <= sbox_value;
                        2'd2: key_temp2 <= sbox_value;
                        default: begin end
                    endcase
                    if (key_byte_index == 2'd3) begin
                        sub_state_reg <= shifted_state;
                        column_index  <= 2'd0;
                        key_g_reg     <= {key_temp0 ^ rcon_value, key_temp1, key_temp2, sbox_value};
                        if (round_number == 4'd10) begin
                            phase <= PH_APPLY;
                        end else begin
                            phase <= PH_MIX;
                        end
                    end else begin
                        key_byte_index <= key_byte_index + 1'b1;
                        phase          <= PH_KEY_REQ;
                    end
                end

                // Circular shift mix: Column at [127:96] is mixed and rotated to [31:0].
                PH_MIX: begin
                    sub_state_reg <= {sub_state_reg[95:0], next_col_in};
                    if (column_index == 2'd3) begin
                        column_index <= 2'd0;
                        phase        <= PH_APPLY;
                    end else begin
                        column_index <= column_index + 1'b1;
                    end
                end

                // Circular shift AddRoundKey: Column at [127:96] is key-expanded & XORed.
                PH_APPLY: begin
                    key_reg       <= {key_reg[95:0], next_key_word};
                    sub_state_reg <= {sub_state_reg[95:0], next_col_in};
                    if (column_index == 2'd3) begin
                        column_index <= 2'd0;
                        byte_count   <= 5'd0;
                        if (round_number == 4'd10) begin
                            round_number <= 4'd0;
                            busy         <= 1'b0;
                            done         <= 1'b1;
                            phase        <= PH_IDLE;
                        end else begin
                            round_number <= round_number + 1'b1;
                            phase        <= PH_SUB_REQ;
                        end
                    end else begin
                        column_index <= column_index + 1'b1;
                    end
                end

                default: phase <= PH_IDLE;
            endcase
        end
    end
endmodule