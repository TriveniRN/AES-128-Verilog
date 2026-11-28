`timescale 1ns / 1ps

module bram_storage (
    input  wire        clk,
    input  wire        we_a,
    input  wire [6:0]  addr_a,
    input  wire [3:0]  din_a,
    input  wire [6:0]  addr_b,
    output reg  [3:0]  dout_b
);

    (* ram_style = "block" *) reg [3:0] mem [0:127];

    always @(posedge clk) begin
        if (we_a)
            mem[addr_a] <= din_a;
    end

    always @(posedge clk) begin
        dout_b <= mem[addr_b];
    end

endmodule