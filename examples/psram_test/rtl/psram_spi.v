`timescale 1ns/1ps

// Exit QPI on four lines, then use SPI commands and quad address/data for 0x38/0xEB.
module psram_spi (
    input  wire        clk,
    input  wire        start,
    input  wire [7:0]  command,
    input  wire [23:0] address,
    input  wire [7:0]  write_byte,
    output wire        ready,
    output reg         done = 1'b0,
    output reg  [15:0] read_data = 16'd0,
    output reg         psram_ce_n = 1'b1,
    output reg         psram_sck = 1'b0,
    inout  wire [3:0]  psram_dq
);
    localparam [2:0] IDLE = 3'd0, SETUP = 3'd1, RISE = 3'd2, SAMPLE = 3'd3,
                     FALL = 3'd4, DESELECT = 3'd5, RECOVER = 3'd6;

    reg [2:0] state = IDLE;
    reg [39:0] tx_shift = 40'd0;
    reg [5:0] cycle = 6'd0;
    reg [5:0] drive_cycles = 6'd0;
    reg [5:0] read_start = 6'd63;
    reg [5:0] last_cycle = 6'd0;
    reg quad_data = 1'b0;
    reg exit_qpi = 1'b0;
    reg [3:0] dq_out = 4'd0;
    reg drive_io0 = 1'b0;
    reg drive_io3_1 = 1'b0;

    wire quad_phase = exit_qpi || (quad_data && cycle >= 6'd8);
    wire driving = cycle < drive_cycles;

    assign ready = (state == IDLE);
    assign psram_dq[0] = drive_io0 ? dq_out[0] : 1'bz;
    assign psram_dq[3:1] = drive_io3_1 ? dq_out[3:1] : 3'bzzz;

    always @(posedge clk) begin
        done <= 1'b0;
        case (state)
            IDLE: if (start) begin
                tx_shift <= {command, address, write_byte};
                read_data <= 16'd0;
                cycle <= 6'd0;
                quad_data <= (command == 8'h38 || command == 8'heb);
                exit_qpi <= command == 8'hf5;
                read_start <= 6'd63;
                case (command)
                    8'hf5: begin drive_cycles <= 6'd2; last_cycle <= 6'd1; end
                    8'h9f: begin
                        drive_cycles <= 6'd32;
                        read_start <= 6'd32;
                        last_cycle <= 6'd47;
                    end
                    8'h03: begin
                        drive_cycles <= 6'd32;
                        read_start <= 6'd32;
                        last_cycle <= 6'd39;
                    end
                    8'h02: begin drive_cycles <= 6'd40; last_cycle <= 6'd39; end // SPI write
                    8'heb: begin
                        drive_cycles <= 6'd14;
                        read_start <= 6'd20; // Six idle clocks after the quad address.
                        last_cycle <= 6'd21;
                    end
                    8'h38: begin drive_cycles <= 6'd16; last_cycle <= 6'd15; end // quad write
                    default: begin drive_cycles <= 6'd8; last_cycle <= 6'd7; end // reset commands
                endcase
                psram_ce_n <= 1'b0;
                state <= SETUP;
            end
            SETUP: begin
                // Change data and direction only while SCK is low.
                dq_out <= quad_phase ? tx_shift[39:36] : {3'b000, tx_shift[39]};
                drive_io0 <= driving;
                drive_io3_1 <= driving && quad_phase;
                state <= RISE;
            end
            RISE: begin
                psram_sck <= 1'b1;
                state <= SAMPLE;
            end
            SAMPLE: begin
                // The chip launches on falling SCK. Sample midway through the high phase.
                if (cycle >= read_start) begin
                    if (quad_phase)
                        read_data <= {read_data[11:0], psram_dq};
                    else
                        read_data <= {read_data[14:0], psram_dq[1]};
                end
                state <= FALL;
            end
            FALL: begin
                psram_sck <= 1'b0;
                if (cycle == last_cycle) begin
                    state <= DESELECT;
                end else begin
                    cycle <= cycle + 1'b1;
                    if (quad_phase)
                        tx_shift <= {tx_shift[35:0], 4'd0};
                    else
                        tx_shift <= {tx_shift[38:0], 1'b0};
                    state <= SETUP;
                end
            end
            DESELECT: begin
                psram_ce_n <= 1'b1;
                drive_io0 <= 1'b0;
                drive_io3_1 <= 1'b0;
                state <= RECOVER;
            end
            RECOVER: begin
                // CE# stays high for at least two FPGA clock cycles (74 ns).
                done <= 1'b1;
                state <= IDLE;
            end
            default: state <= IDLE;
        endcase
    end
endmodule
