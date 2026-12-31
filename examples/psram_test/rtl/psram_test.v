`timescale 1ns/1ps

module psram_test (
    input  wire       clk,
    output wire       psram_ce_n,
    output wire       psram_sck,
    inout  wire [3:0] psram_dq,
    output wire       led_r_n,
    output wire       led_g_n,
    output wire       led_b_n
);
    localparam [3:0] POWER_UP = 4'd0, RESET_ENABLE = 4'd1, RESET_CHIP = 4'd2,
                     RESET_WAIT = 4'd3, READ_ID = 4'd4, SPI_FILL = 4'd5,
                     SPI_VERIFY = 4'd6, QUAD_VERIFY = 4'd7, QUAD_FILL = 4'd8,
                     VERIFY_QUAD_FILL = 4'd9, FINISHED = 4'd10, BAD_ID = 4'd11,
                     SPI_FAILED = 4'd12, EXIT_QPI = 4'd13;

    // Wait 1 ms after FPGA configuration and again after resetting the PSRAM.
    localparam [14:0] WAIT_LAST = 15'd26_999;

    reg [3:0] phase = POWER_UP;
    reg [14:0] wait_cycles = 15'd0;
    reg [4:0] sample_index = 5'd0;
    reg waiting = 1'b0;
    reg quad_read_error = 1'b0;
    reg quad_write_error = 1'b0;
    reg request;
    reg [7:0] command;

    wire ready;
    wire done;
    wire [15:0] read_data;
    wire start = request && ready && !waiting;
    wire [7:0] pattern = {3'b101, sample_index};
    wire [7:0] expected = (phase == QUAD_FILL || phase == VERIFY_QUAD_FILL) ? ~pattern : pattern;

    // Fill each location with a different byte before reading any of them back.
    // A one-hot address for each bit catches aliasing, with extra boundary samples.
    function [23:0] address_at(input [4:0] index);
        case (index)
            5'd23: address_at = 24'h00_0000;
            5'd24: address_at = 24'h00_001f;
            5'd25: address_at = 24'h00_0021;
            5'd26: address_at = 24'h00_03ff;
            5'd27: address_at = 24'h00_0401;
            5'd28: address_at = 24'h2a_aaaa;
            5'd29: address_at = 24'h55_5555;
            5'd30: address_at = 24'h7f_fffe;
            5'd31: address_at = 24'h7f_ffff;
            default: address_at = 24'd1 << index;
        endcase
    endfunction

    always @* begin
        request = 1'b1;
        case (phase)
            EXIT_QPI: command = 8'hf5;
            RESET_ENABLE: command = 8'h66;
            RESET_CHIP: command = 8'h99;
            READ_ID: command = 8'h9f;
            SPI_FILL: command = 8'h02;
            SPI_VERIFY, VERIFY_QUAD_FILL: command = 8'h03;
            QUAD_VERIFY: command = 8'heb;
            QUAD_FILL: command = 8'h38;
            default: begin
                command = 8'd0;
                request = 1'b0;
            end
        endcase
    end

    psram_spi spi (
        .clk(clk),
        .start(start),
        .command(command),
        .address(phase == READ_ID ? 24'd0 : address_at(sample_index)),
        .write_byte(expected),
        .ready(ready),
        .done(done),
        .read_data(read_data),
        .psram_ce_n(psram_ce_n),
        .psram_sck(psram_sck),
        .psram_dq(psram_dq)
    );

    always @(posedge clk) begin
        if (start)
            waiting <= 1'b1;
        if (done)
            waiting <= 1'b0;

        case (phase)
            POWER_UP, RESET_WAIT: begin
                if (wait_cycles == WAIT_LAST) begin
                    wait_cycles <= 15'd0;
                    phase <= (phase == POWER_UP) ? EXIT_QPI : READ_ID;
                end else begin
                    wait_cycles <= wait_cycles + 1'b1;
                end
            end
            EXIT_QPI: if (done) phase <= RESET_ENABLE;
            RESET_ENABLE: if (done) phase <= RESET_CHIP;
            RESET_CHIP: if (done) phase <= RESET_WAIT;
            READ_ID: if (done) begin
                if (read_data == 16'h0d5d)
                    phase <= SPI_FILL;
                else
                    phase <= BAD_ID;
            end
            SPI_FILL, SPI_VERIFY, QUAD_VERIFY, QUAD_FILL, VERIFY_QUAD_FILL: if (done) begin
                sample_index <= sample_index + 1'b1;
                if (sample_index == 5'd31) begin
                    case (phase)
                        SPI_FILL: phase <= SPI_VERIFY;
                        SPI_VERIFY: phase <= QUAD_VERIFY;
                        QUAD_VERIFY: phase <= QUAD_FILL;
                        QUAD_FILL: phase <= VERIFY_QUAD_FILL;
                        VERIFY_QUAD_FILL: phase <= FINISHED;
                        default: phase <= SPI_FAILED;
                    endcase
                end

                // Cross-check each quad direction with the already verified single-line SPI.
                if (read_data[7:0] !== expected) begin
                    case (phase)
                        SPI_VERIFY: phase <= SPI_FAILED;
                        QUAD_VERIFY: quad_read_error <= 1'b1;
                        VERIFY_QUAD_FILL: quad_write_error <= 1'b1;
                        default: begin end
                    endcase
                end
            end
            default: begin end
        endcase
    end

    wire finished = (phase == FINISHED);
    wire quad_failed = quad_read_error || quad_write_error;

    // Blue while running. Red/yellow for ID/SPI. Green, purple, cyan, or white at completion.
    assign led_r_n = !(phase == BAD_ID || phase == SPI_FAILED || (finished && quad_read_error));
    assign led_g_n = !(phase == SPI_FAILED || (finished && (!quad_read_error || quad_write_error)));
    assign led_b_n = (phase == BAD_ID || phase == SPI_FAILED || (finished && !quad_failed));
endmodule
