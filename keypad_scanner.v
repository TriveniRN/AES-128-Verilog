`timescale 1ns/1ps

module keypad_scanner (
    input wire clk,
    input wire reset,
    output reg [3:0] key_row,
    input wire [3:0] key_col,
    output reg key_valid,
    output reg [3:0] key_value
);
    reg [1:0] row_index;
    reg [18:0] scan_counter;
    reg key_latched;
    reg [1:0] detected_column;
    wire key_pressed = (key_col != 4'b1111);

    always @* begin
        key_row = 4'b1111;
        key_row[row_index] = 1'b0;
        detected_column = 2'b00;
        if (!key_col[0])
            detected_column = 2'd0;
        else if (!key_col[1])
            detected_column = 2'd1;
        else if (!key_col[2])
            detected_column = 2'd2;
        else if (!key_col[3])
            detected_column = 2'd3;
    end

    always @(posedge clk) begin
        key_valid <= 1'b0;
        if (reset) begin
            row_index    <= 2'd0;
            scan_counter <= 19'd0;
            key_latched  <= 1'b0;
            key_value    <= 4'd0;
        end else if (scan_counter == 19'd49999) begin
            scan_counter <= 19'd0;
            row_index    <= row_index + 1'b1;
            if (!key_pressed) begin
                key_latched <= 1'b0;
            end else if (!key_latched) begin
                key_latched <= 1'b1;
                key_value   <= {row_index, detected_column};
                key_valid   <= 1'b1;
            end
        end else begin
            scan_counter <= scan_counter + 1'b1;
        end
    end
endmodule