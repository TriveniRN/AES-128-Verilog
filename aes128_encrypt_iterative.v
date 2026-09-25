`timescale 1ns/1ps

// Resource-oriented AES-128 encryptor.
// One S-box is time-shared between SubBytes (16 clocks) and key expansion
// (4 clocks).  The datapath therefore uses 20 clocks per AES round.
module aes128_encrypt_iterative (
    input  wire         clk,
    input  wire         reset,
    input  wire         start,
    input  wire [127:0] plaintext,
    input  wire [127:0] key,
    output reg  [127:0] ciphertext,
    output reg          busy,
    output reg          done
);
    localparam PH_IDLE        = 4'd0;
    localparam PH_SUB_REQ     = 4'd1;
    localparam PH_SUB_CAPTURE = 4'd2;
    localparam PH_KEY_REQ     = 4'd3;
    localparam PH_KEY_CAPTURE = 4'd4;
    localparam PH_MIX         = 4'd5;
    localparam PH_APPLY0      = 4'd6;
    localparam PH_APPLY1      = 4'd7;
    localparam PH_APPLY2      = 4'd8;
    localparam PH_APPLY3      = 4'd9;

    reg [3:0]   phase;
    reg [4:0]   byte_count;
    reg [1:0]   key_byte_index;
    reg [1:0]   column_index;
    reg [3:0]   round_number;
    reg [127:0] key_reg;
    reg [127:0] sub_state_reg;
    reg [7:0]   key_temp0;
    reg [7:0]   key_temp1;
    reg [7:0]   key_temp2;
    reg [7:0]   key_temp3;

    wire [7:0] sbox_address;
    wire [7:0] sbox_value;
    wire [7:0] rcon_value;
    wire [127:0] shifted_state;
    wire [31:0] selected_column;
    wire [31:0] mixed_column;
    wire [31:0] key_g;
    reg [127:0] next_mix_state;

    function [31:0] mix_column;
        input [31:0] column;
        reg [7:0] a0;
        reg [7:0] a1;
        reg [7:0] a2;
        reg [7:0] a3;
        reg [7:0] x0;
        reg [7:0] x1;
        reg [7:0] x2;
        reg [7:0] x3;
        reg [7:0] total;
        begin
            a0 = column[31:24];
            a1 = column[23:16];
            a2 = column[15:8];
            a3 = column[7:0];
            total = a0 ^ a1 ^ a2 ^ a3;
            x0 = a0 ^ a1;
            x1 = a1 ^ a2;
            x2 = a2 ^ a3;
            x3 = a3 ^ a0;
            x0 = x0[7] ? ((x0 << 1) ^ 8'h1b) : (x0 << 1);
            x1 = x1[7] ? ((x1 << 1) ^ 8'h1b) : (x1 << 1);
            x2 = x2[7] ? ((x2 << 1) ^ 8'h1b) : (x2 << 1);
            x3 = x3[7] ? ((x3 << 1) ^ 8'h1b) : (x3 << 1);
            mix_column = {
                a0 ^ total ^ x0,
                a1 ^ total ^ x1,
                a2 ^ total ^ x2,
                a3 ^ total ^ x3
            };
        end
    endfunction

    // The only S-box instance in the encryption core.
    sbox shared_sbox (.clk(clk), .address(sbox_address), .value(sbox_value));
    rcon round_constant (.round_number(round_number), .rcon_value(rcon_value));
    shift_rows shift_stage (.state_in(sub_state_reg), .state_out(shifted_state));

    assign selected_column = (column_index == 2'd0) ? sub_state_reg[127:96] :
                             (column_index == 2'd1) ? sub_state_reg[95:64] :
                             (column_index == 2'd2) ? sub_state_reg[63:32] :
                                                       sub_state_reg[31:0];
    assign mixed_column = mix_column(selected_column);

    always @* begin
        next_mix_state = sub_state_reg;
        case (column_index)
            2'd0: next_mix_state[127:96] = mixed_column;
            2'd1: next_mix_state[95:64]  = mixed_column;
            2'd2: next_mix_state[63:32]  = mixed_column;
            default: next_mix_state[31:0] = mixed_column;
        endcase
    end

    // State bytes are stored in AES column-major order (MSB first).
    assign sbox_address = ((phase == PH_SUB_REQ) || (phase == PH_SUB_CAPTURE)) ?
                          sub_state_reg[127:120] :
                          (key_byte_index == 2'd0) ? key_reg[23:16] :
                          (key_byte_index == 2'd1) ? key_reg[15:8]  :
                          (key_byte_index == 2'd2) ? key_reg[7:0]   :
                                                     key_reg[31:24];

    // key_temp0..3 are S(key[13]), S(key[14]), S(key[15]), S(key[12]).
    assign key_g = {key_temp0 ^ rcon_value, key_temp1, key_temp2, key_temp3};
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            phase          <= PH_IDLE;
            byte_count     <= 0;
            key_byte_index <= 0;
            column_index   <= 0;
            round_number   <= 0;
            key_reg        <= 0;
            sub_state_reg  <= 0;
            key_temp0      <= 0;
            key_temp1      <= 0;
            key_temp2      <= 0;
            key_temp3      <= 0;
            ciphertext     <= 0;
            busy           <= 0;
            done           <= 0;
        end else begin
            done <= 0;
            case (phase)
                PH_IDLE: begin
                    busy <= 0;
                    if (start) begin
                        sub_state_reg <= plaintext ^ key;
                        key_reg      <= key;
                        round_number <= 1;
                        byte_count   <= 0;
                        busy         <= 1;
                        phase        <= PH_SUB_REQ;
                    end
                end

                PH_SUB_REQ: begin
                    phase <= PH_SUB_CAPTURE;
                end

                PH_SUB_CAPTURE: begin
                    sub_state_reg <= {sub_state_reg[119:0], sbox_value};
                    if (byte_count == 5'd15) begin
                        key_byte_index <= 0;
                        column_index <= 0;
                        phase <= PH_KEY_REQ;
                    end else begin
                        byte_count <= byte_count + 1'b1;
                        phase <= PH_SUB_REQ;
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
                        default: key_temp3 <= sbox_value;
                    endcase
                    if (key_byte_index == 2'd3) begin
                        sub_state_reg <= shifted_state;
                        if (round_number == 4'd10) begin
                            phase <= PH_APPLY0;
                        end else begin
                            phase <= PH_MIX;
                        end
                    end else begin
                        key_byte_index <= key_byte_index + 1'b1;
                        phase <= PH_KEY_REQ;
                    end
                end

                PH_MIX: begin
                    sub_state_reg <= next_mix_state;
                    if (column_index == 2'd3) begin
                        phase <= PH_APPLY0;
                    end else begin
                        column_index <= column_index + 1'b1;
                    end
                end

                PH_APPLY0: begin
                    key_reg[127:96] <= key_reg[127:96] ^ key_g;
                    sub_state_reg[127:96] <= sub_state_reg[127:96] ^ key_reg[127:96] ^ key_g;
                    phase <= PH_APPLY1;
                end

                PH_APPLY1: begin
                    key_reg[95:64] <= key_reg[95:64] ^ key_reg[127:96];
                    sub_state_reg[95:64] <= sub_state_reg[95:64] ^ key_reg[95:64] ^ key_reg[127:96];
                    phase <= PH_APPLY2;
                end

                PH_APPLY2: begin
                    key_reg[63:32] <= key_reg[63:32] ^ key_reg[95:64];
                    sub_state_reg[63:32] <= sub_state_reg[63:32] ^ key_reg[63:32] ^ key_reg[95:64];
                    phase <= PH_APPLY3;
                end

                PH_APPLY3: begin
                    key_reg[31:0] <= key_reg[31:0] ^ key_reg[63:32];
                    sub_state_reg[31:0] <= sub_state_reg[31:0] ^ key_reg[31:0] ^ key_reg[63:32];
                    byte_count <= 0;
                    if (round_number == 4'd10) begin
                        ciphertext <= {
                            sub_state_reg[127:96],
                            sub_state_reg[95:64],
                            sub_state_reg[63:32],
                            sub_state_reg[31:0] ^ key_reg[31:0] ^ key_reg[63:32]
                        };
                        round_number <= 0;
                        busy         <= 0;
                        done         <= 1;
                        phase        <= PH_IDLE;
                    end else begin
                        round_number <= round_number + 1'b1;
                        phase        <= PH_SUB_REQ;
                    end
                end

                default: phase <= PH_IDLE;
            endcase
        end
    end
endmodule
