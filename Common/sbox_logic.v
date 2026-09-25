`timescale 1ns/1ps

module sbox_logic (
    input [7:0] address,
    output [7:0] value
);
    function [7:0] gf_mul;
        input [7:0] left;
        input [7:0] right;
        reg [7:0] a;
        reg [7:0] b;
        reg [7:0] product;
        integer index;
        begin
            a = left;
            b = right;
            product = 0;
            for (index = 0; index < 8; index = index + 1) begin
                if (b[0])
                    product = product ^ a;
                a = a[7] ? ((a << 1) ^ 8'h1b) : (a << 1);
                b = b >> 1;
            end
            gf_mul = product;
        end
    endfunction

    function [7:0] gf_inverse;
        input [7:0] value_in;
        reg [7:0] result;
        reg [7:0] base;
        integer index;
        begin
            if (value_in == 0) begin
                gf_inverse = 0;
            end else begin
                result = 8'h01;
                base = value_in;
                for (index = 0; index < 8; index = index + 1) begin
                    if (index != 0)
                        result = gf_mul(result, base);
                    base = gf_mul(base, base);
                end
                gf_inverse = result;
            end
        end
    endfunction

    function [7:0] rotate_left;
        input [7:0] value_in;
        input integer amount;
        begin
            rotate_left = (value_in << amount) | (value_in >> (8 - amount));
        end
    endfunction

    wire [7:0] inverse_value = gf_inverse(address);

    assign value = inverse_value ^ rotate_left(inverse_value, 1)
                 ^ rotate_left(inverse_value, 2)
                 ^ rotate_left(inverse_value, 3)
                 ^ rotate_left(inverse_value, 4)
                 ^ 8'h63;
endmodule
