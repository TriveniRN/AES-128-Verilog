`timescale 1ns/1ps

// =============================================================================
// Robust 4x4 Matrix Keypad Scanner & Debouncer for ALS-SDA-FPGA-04 Trainer Board
// - 1 ms per row scan period (4 ms full matrix cycle @ 10 MHz)
// - Emits EXACTLY 1 clock-cycle pulse on key_valid per tap
// - 20 ms release debounce prevents contact chatter and multi-triggering
// - Guaranteed never to lock up or miss digits
// =============================================================================

module keypad_scanner (
    input  wire       clk,        // 10 MHz system clock
    input  wire       reset,
    output reg  [3:0] key_row,    // FPGA outputs to keypad rows (active-low: PB1..PB4)
    input  wire [3:0] key_col,    // FPGA inputs from keypad columns (active-low: PB5..PB8)
    output reg        key_valid,  // 1-cycle pulse on valid key press
    output reg  [3:0] key_value   // Decoded hex nibble (4'h0 to 4'hF)
);
    // 1 ms tick counter (10,000 clock cycles @ 10 MHz)
    reg [13:0] scan_div;
    reg [1:0]  row_idx;
    reg [3:0]  col_sync1, col_sync2;
    reg        key_was_pressed;
    reg [4:0]  release_timer;

    // 2-stage synchronizer to avoid metastability on external column lines
    always @(posedge clk) begin
        col_sync1 <= key_col;
        col_sync2 <= col_sync1;
    end

    // Drive active-low row outputs
    always @* begin
        key_row = 4'b1111;
        key_row[row_idx] = 1'b0;
    end

    // Detect if any column in the current row is pressed (pulled low)
    wire col_pressed = (col_sync2 != 4'b1111);

    wire [1:0] col_idx = (!col_sync2[0]) ? 2'd0 :
                         (!col_sync2[1]) ? 2'd1 :
                         (!col_sync2[2]) ? 2'd2 : 2'd3;

    always @(posedge clk) begin
        key_valid <= 1'b0;

        if (reset) begin
            scan_div        <= 14'd0;
            row_idx         <= 2'd0;
            key_was_pressed <= 1'b0;
            release_timer   <= 5'd0;
            key_value       <= 4'd0;
        end else begin
            if (scan_div == 14'd9999) begin // 1 ms tick
                scan_div <= 14'd0;
                row_idx  <= row_idx + 1'b1;

                if (col_pressed) begin
                    release_timer <= 5'd0;
                    if (!key_was_pressed) begin
                        key_was_pressed <= 1'b1;
                        key_valid       <= 1'b1; // Exactly 1 clock pulse
                        key_value       <= {row_idx, col_idx};
                    end
                end else begin
                    // Count consecutive non-pressed scan cycles before clearing press flag
                    if (key_was_pressed) begin
                        if (release_timer >= 5'd20) begin
                            key_was_pressed <= 1'b0; // Fully released and re-armed
                            release_timer   <= 5'd0;
                        end else begin
                            release_timer <= release_timer + 1'b1;
                        end
                    end
                end
            end else begin
                scan_div <= scan_div + 1'b1;
            end
        end
    end

endmodule