`timescale 1ns/1ps

module aes128_encrypt_serial_tb;
    reg clk;
    reg reset;
    reg serial_in;
    reg load;
    reg start;
    reg read;
    wire serial_out;
    wire busy;
    wire done;
    reg [255:0] input_vector;
    reg [127:0] received_ciphertext;
    integer index;

    aes128_encrypt_serial_top uut (
        .clk(clk),
        .reset(reset),
        .serial_in(serial_in),
        .load(load),
        .start(start),
        .read(read),
        .serial_out(serial_out),
        .busy(busy),
        .done(done)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("aes128_encrypt_serial.vcd");
        $dumpvars(0, aes128_encrypt_serial_tb);

        clk = 0;
        reset = 1;
        serial_in = 0;
        load = 0;
        start = 0;
        read = 0;
        input_vector = {
            128'h00112233445566778899aabbccddeeff,
            128'h000102030405060708090a0b0c0d0e0f
        };
        received_ciphertext = 0;

        #12;
        reset = 0;

        for (index = 255; index >= 0; index = index - 1) begin
            @(negedge clk);
            serial_in = input_vector[index];
            load = 1;
        end
        @(negedge clk);
        load = 0;
        serial_in = 0;
        start = 1;
        @(negedge clk);
        start = 0;

        wait(done);

        for (index = 127; index >= 0; index = index - 1) begin
            @(negedge clk);
            read = 1;
            @(posedge clk);
            #1;
            received_ciphertext[index] = serial_out;
        end
        read = 0;

        if (received_ciphertext !== 128'h69c4e0d86a7b0430d8cdb78070b4c55a) begin
            $display("FAIL: ciphertext = %h", received_ciphertext);
            $finish(1);
        end
        $display("PASS: serial AES-128 encryption");
        $display("Ciphertext = %h", received_ciphertext);
        $finish;
    end
endmodule
