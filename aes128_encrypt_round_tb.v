`timescale 1ns/1ps

module aes128_encrypt_rounds_tb;
    reg clk;
    reg reset;
    reg start;
    reg [127:0] plaintext;
    reg [127:0] key;
    wire [127:0] ciphertext;
    wire busy;
    wire done;

    // Instantiate your EXISTING module WITHOUT ANY MODIFICATIONS
    aes128_encrypt_iterative uut (
        .clk(clk),
        .reset(reset),
        .start(start),
        .plaintext(plaintext),
        .key(key),
        .load_state_digit(1'b0),
        .load_key_digit(1'b0),
        .input_digit(4'd0),
        .clear_input(1'b0),
        .start_from_loaded(1'b0),
        .ciphertext(ciphertext),
        .key_state(),
        .busy(busy),
        .done(done)
    );

    // 100 MHz clock generation (10 ns period)
    always #5 clk = ~clk;

    // ROUND MONITOR: Uses Verilog Hierarchical Referencing
    // Probes uut.phase, uut.round_number, uut.sub_state_reg, and uut.key_reg directly!
    reg [3:0] cur_round;
    always @(posedge clk) begin
        // When phase 6 (PH_APPLY) reaches column 3, the final column of the round is latched
        if (uut.phase == 3'd6 && uut.column_index == 2'd3) begin
            cur_round = uut.round_number;
            #1; // 1ns delay so uut internal registers settle with the new round results
            $display("--- End of Round %0d ---", cur_round);
            $display("  Round Key:  %032h", uut.key_reg);
            $display("  State:      %032h", uut.sub_state_reg);
            $display("");
        end
    end

    initial begin
        $dumpfile("aes128_encrypt_rounds.vcd");
        $dumpvars(0, aes128_encrypt_rounds_tb);

        clk = 1'b0;
        reset = 1'b1;
        start = 1'b0;

        // NIST FIPS-197 Official Standard Test Vector
        plaintext = 128'h00112233445566778899aabbccddeeff;
        key       = 128'h000102030405060708090a0b0c0d0e0f;

        $display("================================================================");
        $display("          AES-128 ROUND-BY-ROUND INTERMEDIATE MONITOR           ");
        $display("================================================================");
        $display("Initial Plaintext: %032h", plaintext);
        $display("Initial CipherKey: %032h", key);
        $display("");

        #12;
        reset = 1'b0;
        start = 1'b1;
        #10;
        start = 1'b0;

        // Round 0 (Pre-round AddRoundKey)
        #1;
        $display("--- Round 0 (Initial AddRoundKey) ---");
        $display("  Round Key:  %032h", key);
        $display("  State:      %032h", plaintext ^ key);
        $display("");

        // Wait until core completes all 10 rounds
        wait (done);
        #1;

        $display("================================================================");
        $display("FINAL CIPHERTEXT:  %032h", ciphertext);
        if (ciphertext === 128'h69c4e0d86a7b0430d8cdb78070b4c55a) begin
            $display("TEST RESULT:      >>> SUCCESS - MATCHES NIST FIPS-197 <<<");
        end else begin
            $display("TEST RESULT:      >>> FAILED - OUTPUT MISMATCH <<<");
        end
        $display("================================================================");
        $finish;
    end
endmodule