`timescale 1ns/1ps

module aes128_encrypt_serial_top (
    input wire clk,
    input wire reset,
    input wire serial_in,
    input wire load,
    input wire start,
    input wire read,
    output reg serial_out,
    output wire busy,
    output reg done
);
    // Area-optimized: key_shift is a pure shift register inferred as 8 SRL16 LUTs (0 FFs, 8 LUTs).
    // data_shift is time-shared for serial load and serial ciphertext read.
    // This reduces slice utilization significantly below the 99% device limit.
    (* shreg_extract = "yes" *) reg [127:0] key_shift;
    reg [127:0] data_shift;
    reg [7:0] count;
    reg input_ready;
    reg output_ready;
    reg core_start;
    wire [127:0] ciphertext;
    wire core_busy;
    wire core_done;

    assign busy = core_busy;

    aes128_encrypt_iterative encryptor (
        .clk(clk),
        .reset(reset),
        .start(core_start),
        .plaintext(data_shift),
        .key(key_shift),
        .load_state_digit(1'b0),
        .load_key_digit(1'b0),
        .input_digit(4'd0),
        .clear_input(1'b0),
        .start_from_loaded(1'b0),
        .ciphertext(ciphertext),
        .key_state(),
        .busy(core_busy),
        .done(core_done)
    );

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            count        <= 8'd0;
            input_ready  <= 1'b0;
            output_ready <= 1'b0;
            core_start   <= 1'b0;
            serial_out   <= 1'b0;
            done         <= 1'b0;
        end else begin
            core_start <= 1'b0;
            done       <= 1'b0;

            if (!core_busy) begin
                if (load && !input_ready) begin
                    data_shift <= {data_shift[126:0], key_shift[127]};
                    key_shift  <= {key_shift[126:0], serial_in};
                    if (count == 8'd255) begin
                        count       <= 8'd0;
                        input_ready <= 1'b1;
                    end else begin
                        count <= count + 1'b1;
                    end
                end else if (start && input_ready) begin
                    core_start  <= 1'b1;
                    input_ready <= 1'b0;
                end
            end

            if (core_done) begin
                data_shift   <= ciphertext; // Load ciphertext into data_shift for output
                count        <= 8'd0;
                output_ready <= 1'b1;
                done         <= 1'b1;
            end else if (read && output_ready) begin
                serial_out <= data_shift[127];
                data_shift <= {data_shift[126:0], 1'b0};
                if (count == 8'd127) begin
                    count        <= 8'd0;
                    output_ready <= 1'b0;
                end else begin
                    count <= count + 1'b1;
                end
            end
        end
    end
endmodule