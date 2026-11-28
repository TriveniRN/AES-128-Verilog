`timescale 1ns / 1ps

module rcon (
    input  wire [3:0] round_index,
    output reg  [7:0] rcon_value
);

    always @(*) begin
        case (round_index)
            4'd1:    rcon_value = 8'h01;
            4'd2:    rcon_value = 8'h02;
            4'd3:    rcon_value = 8'h04;
            4'd4:    rcon_value = 8'h08;
            4'd5:    rcon_value = 8'h10;
            4'd6:    rcon_value = 8'h20;
            4'd7:    rcon_value = 8'h40;
            4'd8:    rcon_value = 8'h80;
            4'd9:    rcon_value = 8'h1B;
            4'd10:   rcon_value = 8'h36;
            default: rcon_value = 8'h00;
        endcase
    end

endmodule