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
    reg [255:0] input_shift;
    reg [127:0] output_shift;
    reg [7:0] input_count;
    reg [7:0] output_count;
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
        .plaintext(input_shift[255:128]),
        .key(input_shift[127:0]),
        .ciphertext(ciphertext),
        .busy(core_busy),
        .done(core_done)
    );

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            input_shift <= 0;
            output_shift <= 0;
            input_count <= 0;
            output_count <= 0;
            input_ready <= 0;
            output_ready <= 0;
            core_start <= 0;
            serial_out <= 0;
            done <= 0;
        end else begin
            core_start <= 0;
            done <= 0;

            if (!core_busy) begin
                if (load && !input_ready) begin
                    input_shift <= {input_shift[254:0], serial_in};
                    if (input_count == 8'd255) begin
                        input_count <= 0;
                        input_ready <= 1;
                    end else begin
                        input_count <= input_count + 1'b1;
                    end
                end else if (start && input_ready) begin
                    core_start <= 1;
                    input_ready <= 0;
                end
            end

            if (core_done) begin
                output_shift <= ciphertext;
                output_count <= 0;
                output_ready <= 1;
                done <= 1;
            end else if (read && output_ready) begin
                serial_out <= output_shift[127];
                output_shift <= {output_shift[126:0], 1'b0};
                if (output_count == 8'd127) begin
                    output_count <= 0;
                    output_ready <= 0;
                end else begin
                    output_count <= output_count + 1'b1;
                end
            end
        end
    end
endmodule
