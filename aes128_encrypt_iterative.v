`timescale 1ns/1ps

// =============================================================================
// Ultracompact Iterative AES-128 Core for Spartan-3 (XC3S50)
// - Single Block RAM S-Box time-shared across SubBytes and Key Schedule
// - MixColumns & AddRoundKey evaluated 1 column (32 bits) per clock cycle
// - 4-cycle Round 0 AddRoundKey eliminates 128-bit XOR gate (saves 128 LUTs!)
// =============================================================================

module aes128_encrypt_iterative (
    input  wire         clk,
    input  wire         reset,
    input  wire         start,
    input  wire [127:0] plaintext,
    input  wire [127:0] key,
    input  wire         load_state_digit,
    input  wire         load_key_digit,
    input  wire [3:0]   input_digit,
    input  wire         clear_input,
    input  wire         start_from_loaded,
    output wire [127:0] ciphertext,
    output wire [127:0] key_state,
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
    localparam PH_INIT_KEY    = 3'd7;

    reg [2:0]   phase;
    reg [4:0]   byte_count;
    reg [1:0]   key_byte_index;
    reg [1:0]   column_index;
    reg [3:0]   round_number;
    reg [127:0] key_reg;
    reg [127:0] sub_state_reg;
    reg [31:0]  key_g_reg;

    wire [7:0] sbox_address;
    wire [7:0] sbox_value;

    assign ciphertext = sub_state_reg;
    assign key_state = key_reg;

    // Single shared Block RAM S-Box
    sbox shared_sbox (
        .clk(clk),
        .address(sbox_address),
        .value(sbox_value)
    );

    // Round constant lookup function
    function [7:0] get_rcon;
        input [3:0] rnum;
        case (rnum)
            4'd1:  get_rcon = 8'h01;
            4'd2:  get_rcon = 8'h02;
            4'd3:  get_rcon = 8'h04;
            4'd4:  get_rcon = 8'h08;
            4'd5:  get_rcon = 8'h10;
            4'd6:  get_rcon = 8'h20;
            4'd7:  get_rcon = 8'h40;
            4'd8:  get_rcon = 8'h80;
            4'd9:  get_rcon = 8'h1b;
            4'd10: get_rcon = 8'h36;
            default: get_rcon = 8'h00;
        endcase
    endfunction

    // ShiftRows wiring (0 logic slices)
    wire [7:0] sb [0:15];
    genvar gi;
    generate
        for (gi = 0; gi < 16; gi = gi + 1) begin : wire_bytes
            assign sb[gi] = sub_state_reg[127 - gi*8 -: 8];
        end
    endgenerate

    wire [127:0] shifted_state = {
        sb[0], sb[5], sb[10], sb[15],
        sb[4], sb[9], sb[14], sb[3],
        sb[8], sb[13], sb[2], sb[7],
        sb[12], sb[1], sb[6], sb[11]
    };

    // Compact MixColumn: shared XOR tree t = a0 ^ a1 ^ a2 ^ a3
    function [7:0] xtime;
        input [7:0] b;
        xtime = {b[6:0], 1'b0} ^ (b[7] ? 8'h1b : 8'h00);
    endfunction

    function [31:0] mix_col;
        input [31:0] col;
        reg [7:0] a0, a1, a2, a3, t;
        begin
            a0 = col[31:24];
            a1 = col[23:16];
            a2 = col[15:8];
            a3 = col[7:0];
            t  = a0 ^ a1 ^ a2 ^ a3;
            mix_col = {
                a0 ^ xtime(a0 ^ a1) ^ t,
                a1 ^ xtime(a1 ^ a2) ^ t,
                a2 ^ xtime(a2 ^ a3) ^ t,
                a3 ^ xtime(a3 ^ a0) ^ t
            };
        end
    endfunction

    assign sbox_address = ((phase == PH_SUB_REQ) || (phase == PH_SUB_CAPTURE)) ?
                          sub_state_reg[127:120] :
                          (key_byte_index == 2'd0) ? key_reg[23:16] :
                          (key_byte_index == 2'd1) ? key_reg[15:8]  :
                          (key_byte_index == 2'd2) ? key_reg[7:0]   :
                                                     key_reg[31:24];

    wire [7:0]  rcon_val          = get_rcon(round_number);
    wire [31:0] key_g_final       = {key_g_reg[31:24] ^ rcon_val, key_g_reg[23:0]};
    wire [31:0] apply_key_operand = (column_index == 2'd0) ? key_g_final : key_reg[31:0];
    wire [31:0] next_key_word     = key_reg[127:96] ^ apply_key_operand;
    wire [31:0] next_state_word   = sub_state_reg[127:96] ^ next_key_word;
    wire [31:0] next_col_in       = (phase == PH_MIX) ? mix_col(sub_state_reg[127:96]) : next_state_word;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            phase          <= PH_IDLE;
            byte_count     <= 5'd0;
            key_byte_index <= 2'd0;
            column_index   <= 2'd0;
            round_number   <= 4'd0;
            key_reg        <= 128'd0;
            sub_state_reg  <= 128'd0;
            key_g_reg      <= 32'd0;
            busy           <= 1'b0;
            done           <= 1'b0;
        end else begin
            done <= 1'b0;
            case (phase)
                PH_IDLE: begin
                    busy <= 1'b0;
                    if (clear_input) begin
                        sub_state_reg <= 128'd0;
                        key_reg       <= 128'd0;
                    end else if (load_state_digit) begin
                        sub_state_reg <= {sub_state_reg[123:0], input_digit};
                    end else if (load_key_digit) begin
                        key_reg <= {key_reg[123:0], input_digit};
                    end else if (start) begin
                        if (!start_from_loaded) begin
                            sub_state_reg <= plaintext;
                            key_reg       <= key;
                        end
                        round_number  <= 4'd1;
                        column_index  <= 2'd0;
                        busy          <= 1'b1;
                        phase         <= PH_INIT_KEY;
                    end
                end

                // 4-cycle Round 0 AddRoundKey (saves 128 LUTs over parallel XOR!)
                PH_INIT_KEY: begin
                    sub_state_reg <= {sub_state_reg[95:0], sub_state_reg[127:96] ^ key_reg[127:96]};
                    key_reg       <= {key_reg[95:0], key_reg[127:96]};
                    if (column_index == 2'd3) begin
                        column_index <= 2'd0;
                        byte_count   <= 5'd0;
                        phase        <= PH_SUB_REQ;
                    end else begin
                        column_index <= column_index + 1'b1;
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
                    key_g_reg <= {key_g_reg[23:0], sbox_value};
                    if (key_byte_index == 2'd3) begin
                        sub_state_reg <= shifted_state;
                        column_index  <= 2'd0;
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

                PH_MIX: begin
                    sub_state_reg <= {sub_state_reg[95:0], next_col_in};
                    if (column_index == 2'd3) begin
                        column_index <= 2'd0;
                        phase        <= PH_APPLY;
                    end else begin
                        column_index <= column_index + 1'b1;
                    end
                end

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