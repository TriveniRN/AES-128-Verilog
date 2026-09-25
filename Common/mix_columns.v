`timescale 1ns/1ps

module mix_columns (
    input  [127:0] state_in,
    output [127:0] state_out
);
    function [7:0] xtime;
        input [7:0] value;
        begin
            xtime = value[7] ? ((value << 1) ^ 8'h1b) : (value << 1);
        end
    endfunction

    function [31:0] mix_column;
        input [31:0] column;
        reg [7:0] a0;
        reg [7:0] a1;
        reg [7:0] a2;
        reg [7:0] a3;
        begin
            a0 = column[31:24];
            a1 = column[23:16];
            a2 = column[15:8];
            a3 = column[7:0];
            mix_column = {
                xtime(a0) ^ (xtime(a1) ^ a1) ^ a2 ^ a3,
                a0 ^ xtime(a1) ^ (xtime(a2) ^ a2) ^ a3,
                a0 ^ a1 ^ xtime(a2) ^ (xtime(a3) ^ a3),
                (xtime(a0) ^ a0) ^ a1 ^ a2 ^ xtime(a3)
            };
        end
    endfunction

    assign state_out = {
        mix_column(state_in[127:96]),
        mix_column(state_in[95:64]),
        mix_column(state_in[63:32]),
        mix_column(state_in[31:0])
    };
endmodule
