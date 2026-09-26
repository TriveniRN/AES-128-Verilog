`timescale 1ns/1ps

module lcd_controller (
    input wire clk,
    input wire reset,
    input wire refresh,
    input wire [63:0] text_in,
    output reg lcd_rs,
    output reg lcd_rw,
    output reg lcd_e,
    output reg [3:0] lcd_data
);
    reg [3:0] state;
    reg [19:0] timer;
    reg [3:0] char_index;
    reg [7:0] current_char;

    localparam POWER_UP  = 4'd0;
    localparam INIT_1    = 4'd1;
    localparam INIT_2    = 4'd2;
    localparam INIT_3    = 4'd3;
    localparam INIT_4    = 4'd4;
    localparam SEND_HIGH = 4'd5;
    localparam SEND_LOW  = 4'd6;
    localparam WAIT      = 4'd7;
    localparam INIT_5    = 4'd8;

    function [7:0] hex_ascii;
        input [3:0] value;
        begin
            case (value)
                4'h0: hex_ascii = "0";
                4'h1: hex_ascii = "1";
                4'h2: hex_ascii = "2";
                4'h3: hex_ascii = "3";
                4'h4: hex_ascii = "4";
                4'h5: hex_ascii = "5";
                4'h6: hex_ascii = "6";
                4'h7: hex_ascii = "7";
                4'h8: hex_ascii = "8";
                4'h9: hex_ascii = "9";
                4'hA: hex_ascii = "A";
                4'hB: hex_ascii = "B";
                4'hC: hex_ascii = "C";
                4'hD: hex_ascii = "D";
                4'hE: hex_ascii = "E";
                default: hex_ascii = "F";
            endcase
        end
    endfunction

    // Dynamic nibble decoding directly from text_in
    always @* begin
        case (char_index)
            4'd0: current_char = hex_ascii(text_in[63:60]);
            4'd1: current_char = hex_ascii(text_in[59:56]);
            4'd2: current_char = hex_ascii(text_in[55:52]);
            4'd3: current_char = hex_ascii(text_in[51:48]);
            4'd4: current_char = hex_ascii(text_in[47:44]);
            4'd5: current_char = hex_ascii(text_in[43:40]);
            4'd6: current_char = hex_ascii(text_in[39:36]);
            4'd7: current_char = hex_ascii(text_in[35:32]);
            4'd8: current_char = hex_ascii(text_in[31:28]);
            4'd9: current_char = hex_ascii(text_in[27:24]);
            4'd10: current_char = hex_ascii(text_in[23:20]);
            4'd11: current_char = hex_ascii(text_in[19:16]);
            4'd12: current_char = hex_ascii(text_in[15:12]);
            4'd13: current_char = hex_ascii(text_in[11:8]);
            4'd14: current_char = hex_ascii(text_in[7:4]);
            default: current_char = hex_ascii(text_in[3:0]);
        endcase
    end

    always @(posedge clk) begin
        lcd_e  <= 1'b0;
        lcd_rw <= 1'b0;

        if (reset) begin
            state      <= POWER_UP;
            timer      <= 20'd0;
            char_index <= 4'd0;
            lcd_rs     <= 1'b0;
            lcd_data   <= 4'd0;
        end else if (refresh && state == WAIT) begin
            char_index <= 4'd0;
            state      <= SEND_HIGH;
        end else if (timer != 20'd0) begin
            timer <= timer - 1'b1;
        end else begin
            case (state)
                POWER_UP: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 4'h3;
                    lcd_e    <= 1'b1;
                    timer    <= 20'd200000; // 20 ms @ 10 MHz
                    state    <= INIT_1;
                end
                INIT_1: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 4'h3;
                    lcd_e    <= 1'b1;
                    timer    <= 20'd50000;  // 5 ms @ 10 MHz
                    state    <= INIT_2;
                end
                INIT_2: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 4'h3;
                    lcd_e    <= 1'b1;
                    timer    <= 20'd5000;   // 500 us @ 10 MHz
                    state    <= INIT_3;
                end
                INIT_3: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 4'h2;
                    lcd_e    <= 1'b1;
                    timer    <= 20'd5000;   // 500 us @ 10 MHz
                    state    <= INIT_4;
                end
                INIT_4: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 4'h2;
                    lcd_e    <= 1'b1;
                    timer    <= 20'd5000;
                    state    <= INIT_5;
                end
                INIT_5: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 4'h8;
                    lcd_e    <= 1'b1;
                    timer    <= 20'd5000;
                    state    <= WAIT;
                end
                SEND_HIGH: begin
                    lcd_rs   <= 1'b1;
                    lcd_data <= current_char[7:4];
                    lcd_e    <= 1'b1;
                    timer    <= 20'd5;      // 500 ns pulse width
                    state    <= SEND_LOW;
                end
                SEND_LOW: begin
                    lcd_rs   <= 1'b1;
                    lcd_data <= current_char[3:0];
                    lcd_e    <= 1'b1;
                    timer    <= 20'd500;    // 50 us write cycle
                    if (char_index == 4'd15) begin
                        state <= WAIT;
                    end else begin
                        char_index <= char_index + 1'b1;
                        state      <= SEND_HIGH;
                    end
                end
                default: begin
                    state <= WAIT;
                end
            endcase
        end
    end
endmodule