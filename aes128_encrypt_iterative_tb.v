`timescale 1ns/1ps

module aes128_encrypt_iterative_tb;
    reg clk;
    reg reset;
    reg start;
    reg [127:0] plaintext;
    reg [127:0] key;
    reg load_state_digit;
    reg load_key_digit;
    reg [3:0] input_digit;
    reg clear_input;
    reg start_from_loaded;
    wire [127:0] ciphertext;
    wire busy;
    wire done;

    aes128_encrypt_iterative uut (
        .clk(clk),
        .reset(reset),
        .start(start),
        .plaintext(plaintext),
        .key(key),
        .load_state_digit(load_state_digit),
        .load_key_digit(load_key_digit),
        .input_digit(input_digit),
        .clear_input(clear_input),
        .start_from_loaded(start_from_loaded),
        .ciphertext(ciphertext),
        .key_state(),
        .busy(busy),
        .done(done)
    );

    always #5 clk = ~clk;

    task load_nibbles;
        input [127:0] data;
        input load_key;
        integer digit;
        begin
            for (digit = 31; digit >= 0; digit = digit - 1) begin
                @(negedge clk);
                input_digit = data[digit*4 +: 4];
                load_state_digit = !load_key;
                load_key_digit = load_key;
            end
            @(negedge clk);
            load_state_digit = 1'b0;
            load_key_digit = 1'b0;
        end
    endtask

    initial begin
        $dumpfile("aes128_encrypt_iterative.vcd");
        $dumpvars(0, aes128_encrypt_iterative_tb);
        clk = 1'b0;
        reset = 1'b1;
        start = 1'b0;
        load_state_digit = 1'b0;
        load_key_digit = 1'b0;
        input_digit = 4'd0;
        clear_input = 1'b0;
        start_from_loaded = 1'b1;
        plaintext = 128'h00112233445566778899aabbccddeeff;
        key = 128'h000102030405060708090a0b0c0d0e0f;

        #12;
        reset = 1'b0;

        load_nibbles(plaintext, 1'b0);
        load_nibbles(key, 1'b1);

        @(negedge clk);
        start = 1'b1;
        @(negedge clk);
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
