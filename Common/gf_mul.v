`timescale 1ns/1ps

module gf_mul (
    input  [7:0] a,
    input  [7:0] b,
    output reg [7:0] product
);
    integer i;
    reg [7:0] aa;
    reg [7:0] bb;
    always @* begin
        aa = a;
        bb = b;
        product = 0;
        for (i = 0; i < 8; i = i + 1) begin
            if (bb[0]) product = product ^ aa;
            aa = aa[7] ? ((aa << 1) ^ 8'h1b) : (aa << 1);
            bb = bb >> 1;
        end
    end
endmodule
