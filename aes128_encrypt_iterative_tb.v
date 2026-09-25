`timescale 1ns/1ps

module aes128_encrypt_iterative_tb;
    reg clk;
    reg reset;
    reg start;
    reg [127:0] plaintext;
    reg [127:0] key;
    wire [127:0] ciphertext;
    wire busy;
    wire done;

    aes128_encrypt_iterative uut (
        .clk(clk),
        .reset(reset),
        .start(start),
        .plaintext(plaintext),
        .key(key),
        .ciphertext(ciphertext),
        .busy(busy),
        .done(done)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("aes128_encrypt_iterative.vcd");
        $dumpvars(0, aes128_encrypt_iterative_tb);
        clk = 1'b0;
        reset = 1'b1;
        start = 1'b0;
        plaintext = 128'h00112233445566778899aabbccddeeff;
        key = 128'h000102030405060708090a0b0c0d0e0f;

        #12;
        reset = 1'b0;
        start = 1'b1;
        #10;
        start = 1'b0;

        wait (done);
        #1;
        if (ciphertext !== 128'h69c4e0d86a7b0430d8cdb78070b4c55a) begin
            $display("FAIL: ciphertext = %h", ciphertext);
            $finish(1);
        end
        $display("PASS: iterative AES-128 encryption");
        $display("Ciphertext = %h", ciphertext);
        $finish;
    end
endmodule
