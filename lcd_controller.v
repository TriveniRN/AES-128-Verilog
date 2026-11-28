`timescale 1ns/1ps

module lcd_controller (
    input  wire       clk,          // 10 MHz system clock
    input  wire       reset,
    output reg  [4:0] char_index,   // Current character index (0..31)
    input  wire [7:0] char_ascii,   // Combinational ASCII character from top
    output reg        frame_done,   // 1-cycle pulse when full 32-char screen refresh completes
    output reg        lcd_rs,       // Register Select (0=Cmd, 1=Data)
    output wire       lcd_rw,       // Read/Write (tied to GND)
    output reg        lcd_e,        // Enable strobe
    output reg  [3:0] lcd_data      // 4-bit Data Bus
);
    assign lcd_rw = 1'b0; // Write only

    // 10 us prescaler tick generator (100 clock cycles @ 10 MHz)
    reg [6:0] pre_cnt;
    wire tick_10us = (pre_cnt == 7'd99);
    always @(posedge clk) begin
        if (reset || tick_10us)
            pre_cnt <= 7'd0;
        else
            pre_cnt <= pre_cnt + 1'b1;
    end

    // FSM States
    localparam S_PWR_WAIT  = 3'd0;
    localparam S_INIT_NIB  = 3'd1;
    localparam S_INIT_CMD  = 3'd2;
    localparam S_IDLE      = 3'd3;
    localparam S_SEND_HIGH = 3'd4;
    localparam S_SEND_LOW  = 3'd5;
    localparam S_EXEC_WAIT = 3'd6;

    reg [2:0]  state;
    reg [1:0]  init_nib_idx;
    reg [1:0]  init_cmd_idx;
    reg        in_init_seq;
    reg [5:0]  step;
    reg [11:0] timer; // Counts in 10 us units

    // Initial 4-bit nibbles
    reg [3:0] nib_val;
    always @* begin
        case (init_nib_idx)
            2'd0: nib_val = 4'h3;
            2'd1: nib_val = 4'h3;
            2'd2: nib_val = 4'h3;
            default: nib_val = 4'h2;
        endcase
    end

    // Init commands: 0x28 (Function Set), 0x0C (Display ON), 0x01 (Clear), 0x06 (Entry Mode)
    reg [7:0] init_cmd_byte;
    always @* begin
        case (init_cmd_idx)
            2'd0: init_cmd_byte = 8'h28;
            2'd1: init_cmd_byte = 8'h0C;
            2'd2: init_cmd_byte = 8'h01;
            default: init_cmd_byte = 8'h06;
        endcase
    end

    wire is_cmd_step  = (step == 6'd0) || (step == 6'd17);
    wire is_data_step = !is_cmd_step;
    wire [7:0] screen_byte = (step == 6'd0)  ? 8'h80 :
                             (step == 6'd17) ? 8'hC0 : char_ascii;
    wire screen_rs = is_data_step;

    wire [7:0] cur_byte = in_init_seq ? init_cmd_byte : screen_byte;
    wire       cur_rs   = in_init_seq ? 1'b0          : screen_rs;

    always @(posedge clk) begin
        frame_done <= 1'b0;

        if (reset) begin
            state        <= S_PWR_WAIT;
            init_nib_idx <= 2'd0;
            init_cmd_idx <= 2'd0;
            in_init_seq  <= 1'b1;
            step         <= 6'd0;
            char_index   <= 5'd0;
            timer        <= 12'd2000; // 20 ms power-on wait (2000 * 10 us)
            lcd_rs       <= 1'b0;
            lcd_e        <= 1'b0;
            lcd_data     <= 4'd0;
        end else if (tick_10us) begin
            lcd_e <= 1'b0;

            if (timer != 12'd0) begin
                timer <= timer - 1'b1;
            end else begin
                case (state)
                    // 1. Power-on wait
                    S_PWR_WAIT: begin
                        lcd_rs       <= 1'b0;
                        lcd_data     <= 4'h3;
                        lcd_e        <= 1'b1;
                        timer        <= 12'd500;
                        init_nib_idx <= 2'd1;
                        state        <= S_INIT_NIB;
                    end

                    // 2. Initial nibble sequence (0x3, 0x3, 0x2)
                    S_INIT_NIB: begin
                        lcd_rs   <= 1'b0;
                        lcd_data <= nib_val;
                        lcd_e    <= 1'b1;
                        timer    <= 12'd20;

                        if (init_nib_idx == 2'd3) begin
                            init_cmd_idx <= 2'd0;
                            in_init_seq  <= 1'b1;
                            state        <= S_INIT_CMD;
                        end else begin
                            init_nib_idx <= init_nib_idx + 1'b1;
                        end
                    end

                    // 3. Init command
                    S_INIT_CMD: begin
                        state <= S_SEND_HIGH;
                    end

                    // 4. Idle
                    S_IDLE: begin
                        step       <= 6'd0;
                        char_index <= 5'd0;
                        state      <= S_SEND_HIGH;
                    end

                    // 5. Send High Nibble
                    S_SEND_HIGH: begin
                        lcd_rs   <= cur_rs;
                        lcd_data <= cur_byte[7:4];
                        lcd_e    <= 1'b1;
                        timer    <= 12'd1;
                        state    <= S_SEND_LOW;
                    end

                    // 6. Send Low Nibble
                    S_SEND_LOW: begin
                        lcd_rs   <= cur_rs;
                        lcd_data <= cur_byte[3:0];
                        lcd_e    <= 1'b1;
                        timer    <= 12'd1;
                        state    <= S_EXEC_WAIT;
                    end

                    // 7. Execution Delay & Step Sequencer
                    S_EXEC_WAIT: begin
                        timer <= (cur_byte == 8'h01 && !cur_rs) ? 12'd200 : 12'd5;

                        if (in_init_seq) begin
                            if (init_cmd_idx == 2'd3) begin
                                init_cmd_idx <= 2'd0;
                                in_init_seq  <= 1'b0;
                                state        <= S_IDLE;
                                timer        <= 12'd2500;
                            end else begin
                                init_cmd_idx <= init_cmd_idx + 1'b1;
                                state        <= S_INIT_CMD;
                            end
                        end else begin
                            if (is_data_step) begin
                                char_index <= char_index + 1'b1;
                            end

                            if (step == 6'd33) begin
                                step       <= 6'd0;
                                char_index <= 5'd0;
                                state      <= S_IDLE;
                                timer      <= 12'd2500;
                                frame_done <= 1'b1;
                            end else begin
                                step  <= step + 1'b1;
                                state <= S_SEND_HIGH;
                            end
                        end
                    end

                    default: state <= S_IDLE;
                endcase
            end
        end
    end

endmodule