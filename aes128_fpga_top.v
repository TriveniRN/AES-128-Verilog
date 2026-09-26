`timescale 1ns/1ps

module aes128_fpga_top (
    input wire clk_10mhz,
    output wire [3:0] key_row,
    input wire [3:0] key_col,
    output wire lcd_rs,
    output wire lcd_rw,
    output wire lcd_e,
    output wire [3:0] lcd_data
);
    // Power-on reset generator (32 cycles at 10 MHz = 3.2 us reset pulse)
    reg [4:0] startup_counter = 5'd0;
    wire reset = (startup_counter != 5'd31);

    wire key_valid;
    wire [3:0] key_value;

    // Area-optimized: data_reg is time-shared between Plaintext input and Ciphertext output.
    // Eliminates 128 redundant flip-flops (64 Spartan-3 slices).
    reg [127:0] data_reg;
    reg [127:0] key_reg;
    reg [5:0] digit_count;
    reg [1:0] input_state;
    reg encrypt_start;
    reg lcd_refresh;
    reg display_page;
    wire [127:0] ciphertext;
    wire encrypt_busy;
    wire encrypt_done;
    wire [63:0] lcd_text = display_page ? data_reg[63:0] : data_reg[127:64];

    localparam LOAD_DATA      = 2'd0;
    localparam LOAD_KEY       = 2'd1;
    localparam WAIT_COMMAND   = 2'd2;
    localparam DISPLAY_RESULT = 2'd3;

    keypad_scanner scanner (
        .clk(clk_10mhz),
        .reset(reset),
        .key_row(key_row),
        .key_col(key_col),
        .key_valid(key_valid),
        .key_value(key_value)
    );

    aes128_encrypt_iterative encryptor (
        .clk(clk_10mhz),
        .reset(reset),
        .start(encrypt_start),
        .plaintext(data_reg),
        .key(key_reg),
        .ciphertext(ciphertext),
        .busy(encrypt_busy),
        .done(encrypt_done)
    );

    lcd_controller lcd (
        .clk(clk_10mhz),
        .reset(reset),
        .refresh(lcd_refresh),
        .text_in(lcd_text),
        .lcd_rs(lcd_rs),
        .lcd_rw(lcd_rw),
        .lcd_e(lcd_e),
        .lcd_data(lcd_data)
    );

    always @(posedge clk_10mhz) begin
        if (startup_counter != 5'd31)
            startup_counter <= startup_counter + 1'b1;
        encrypt_start <= 1'b0;
        lcd_refresh   <= 1'b0;

        if (reset) begin
            data_reg     <= 128'd0;
            key_reg      <= 128'd0;
            digit_count  <= 6'd0;
            input_state  <= LOAD_DATA;
            display_page <= 1'b0;
        end else if (key_valid && !encrypt_busy) begin
            if (input_state == LOAD_DATA) begin
                data_reg <= {data_reg[123:0], key_value};
                if (digit_count == 6'd31) begin
                    digit_count <= 6'd0;
                    input_state <= LOAD_KEY;
                end else
                    digit_count <= digit_count + 1'b1;
            end else if (input_state == LOAD_KEY) begin
                key_reg <= {key_reg[123:0], key_value};
                if (digit_count == 6'd31) begin
                    digit_count <= 6'd0;
                    input_state <= WAIT_COMMAND;
                end else
                    digit_count <= digit_count + 1'b1;
            end else if (input_state == WAIT_COMMAND && key_value == 4'he) begin
                encrypt_start <= 1'b1;
                input_state   <= DISPLAY_RESULT;
            end else if (input_state == DISPLAY_RESULT && key_value < 4'd2) begin
                display_page <= key_value[0];
                lcd_refresh  <= 1'b1;
            end
        end

        if (encrypt_done) begin
            data_reg     <= ciphertext; // Time-share data_reg to hold final ciphertext
            display_page <= 1'b0;
            lcd_refresh  <= 1'b1;
        end
    end
endmodule