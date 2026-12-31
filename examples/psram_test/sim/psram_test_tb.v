`timescale 1ns/1ps

module psram_test_tb;
    reg clk = 1'b0;
    always #18.518 clk = ~clk;

    localparam [17:0] EXPECTED_LEDS = {3'b000, 3'b100, 3'b010, 3'b001, 3'b011, 3'b101};

    for (genvar trial = 0; trial < 6; trial = trial + 1) begin : cases
        wire ce_n, sck;
        wire [3:0] dq;
        wire [2:0] led_n;

        psram_test dut (
            .clk(clk), .psram_ce_n(ce_n), .psram_sck(sck), .psram_dq(dq),
            .led_r_n(led_n[2]), .led_g_n(led_n[1]), .led_b_n(led_n[0])
        );
        psram_model #(
            .ABSENT(trial == 1),
            .START_IN_QPI(trial == 0),
            .ALIAS_A22(trial == 2),
            .CORRUPT_QUAD_READ(trial == 3 || trial == 5),
            .IGNORE_QUAD_WRITE(trial == 4 || trial == 5)
        ) ram (.ce_n(ce_n), .sck(sck), .dq(dq));

        initial begin
            #3_000_000;
            if (led_n !== EXPECTED_LEDS[3*trial +: 3] || ce_n !== 1'b1 || sck !== 1'b0)
                $fatal(1, "Case %0d: expected LED %b and idle SPI, got %b CE=%b SCK=%b",
                       trial, EXPECTED_LEDS[3*trial +: 3], led_n, ce_n, sck);
            if (trial == 0 && (ram.used != 32 || ram.spi_writes != 32 || ram.spi_reads != 64 ||
                              ram.quad_writes != 32 || ram.quad_reads != 32))
                $fatal(1, "Expected 32 distinct addresses and all SPI and quad passes");
        end
    end

    initial begin
        #3_001_000;
        $display("PASS: PSRAM read/write, missing chip, address alias and both quad fault indicators");
        $finish;
    end
endmodule

// A sparse, bus-level model of the LY68L6400 commands exercised by the example.
module psram_model #(
    parameter ABSENT = 0,
    parameter START_IN_QPI = 0,
    parameter ALIAS_A22 = 0,
    parameter CORRUPT_QUAD_READ = 0,
    parameter IGNORE_QUAD_WRITE = 0
)(
    input wire ce_n,
    input wire sck,
    inout wire [3:0] dq
);
    reg [7:0] cmd, payload;
    reg [23:0] address;
    reg [23:0] addresses [0:31];
    reg [7:0] bytes [0:31];
    reg [3:0] dout = 4'bzzzz;
    reg reset_enabled = 1'b0;
    reg initialized = 1'b0;
    reg qpi = START_IN_QPI;
    reg exit_transaction;
    integer clocks, byte_slot;
    integer used = 0;
    integer spi_writes = 0, spi_reads = 0, quad_writes = 0, quad_reads = 0;
    time selected_at, deselected_at = 0;

    // The model drives SPI data up to 6 ns after falling SCK or releases it after CE# rises.
    assign #6 dq = (ce_n || ABSENT) ? 4'bzzzz : dout;

    function integer slot(input [23:0] key);
        reg [23:0] physical_address;
        begin
            physical_address = ALIAS_A22 ? (key & 24'h3f_ffff) : key;
            slot = -1;
            for (integer i = 0; i < used; i = i + 1)
                if (addresses[i] == physical_address)
                    slot = i;
        end
    endfunction

    function [7:0] read_byte(input [23:0] key);
        integer index;
        begin
            index = slot(key);
            read_byte = (index < 0) ? 8'h00 : bytes[index];
        end
    endfunction

    always @(negedge ce_n) begin
        if (sck !== 1'b0 || $time < 150_000 || $time - deselected_at < 50)
            $fatal(1, "SPI idle or CE# setup interval violated");
        selected_at = $time;
        clocks = 0;
        cmd = 0;
        address = 0;
        payload = 0;
        dout = 4'bzzzz;
        exit_transaction = qpi;
    end

    always @(posedge sck) if (!ce_n) begin
        if (clocks == 0 && dq === 4'hf)
            exit_transaction = 1;
        if (exit_transaction) begin
            cmd = {cmd[3:0], dq};
        end else if (clocks < 8) begin
            if (dq[3:1] !== 3'bzzz)
                $fatal(1, "Command must drive IO0 only");
            cmd = {cmd[6:0], dq[0]};
        end else if (cmd == 8'h38 || cmd == 8'heb) begin
            if (clocks < 14)
                address = {address[19:0], dq};
            else if (cmd == 8'h38)
                payload = {payload[3:0], dq};
            else if (clocks < 20 && dq !== 4'bzzzz)
                $fatal(1, "Quad read must release all DQ during the six dummy clocks");
        end else if (clocks < 32) begin
            address = {address[22:0], dq[0]};
        end else if (cmd == 8'h02) begin
            payload = {payload[6:0], dq[0]};
        end
        clocks = clocks + 1;
    end

    always @(negedge sck) if (!ce_n && initialized) begin : launch_data
        reg [15:0] id_word;
        reg [7:0] data_byte;
        id_word = 16'h0d5d;
        data_byte = read_byte(address);
        if (cmd == 8'h9f && clocks >= 32 && clocks < 48)
            dout = {2'bzz, id_word[47 - clocks], 1'bz};
        else if (cmd == 8'h03 && clocks >= 32 && clocks < 40)
            dout = {2'bzz, data_byte[39 - clocks], 1'bz};
        else if (cmd == 8'heb && clocks >= 20 && clocks < 22) begin
            if (CORRUPT_QUAD_READ)
                data_byte = data_byte ^ 8'h11;
            dout = (clocks == 20) ? data_byte[7:4] : data_byte[3:0];
        end
    end

    always @(posedge ce_n) if ($time != 0) begin
        if (sck !== 1'b0 || $time - selected_at > 8_000)
            $fatal(1, "SCK must be low and CE# low time must be at most 8 us");
        deselected_at = $time;
        case (cmd)
            8'hf5: begin
                if (!exit_transaction || clocks != 2)
                    $fatal(1, "QPI exit must drive 0xF5 across two clocks");
                qpi = 0;
            end
            8'h66: reset_enabled = (clocks == 8);
            8'h99: initialized = reset_enabled && (clocks == 8);
            8'h9f: if (!initialized || address != 0 || clocks != 48)
                $fatal(1, "Expected reset then 0x9F, zero address and 16 ID bits");
            8'h03: begin
                if (clocks != 40)
                    $fatal(1, "SPI read must clock 40 bits");
                spi_reads = spi_reads + 1;
            end
            8'heb: begin
                if (clocks != 22)
                    $fatal(1, "Quad read must clock 22 cycles");
                quad_reads = quad_reads + 1;
            end
            8'h02, 8'h38: begin
                if (cmd == 8'h02) begin
                    if (clocks != 40)
                        $fatal(1, "SPI write must clock 40 bits");
                    spi_writes = spi_writes + 1;
                end else begin
                    if (clocks != 16)
                        $fatal(1, "Quad write must clock 16 cycles");
                    quad_writes = quad_writes + 1;
                end
                if (cmd == 8'h02 || !IGNORE_QUAD_WRITE) begin
                    byte_slot = slot(address);
                    if (byte_slot < 0) begin
                        if (used == 32)
                            $fatal(1, "Write addressed more than 32 test locations");
                        byte_slot = used;
                        used = used + 1;
                        addresses[byte_slot] = ALIAS_A22 ? (address & 24'h3f_ffff) : address;
                    end
                    bytes[byte_slot] = payload;
                end
            end
            default: $fatal(1, "Unexpected PSRAM command %h", cmd);
        endcase
    end
endmodule
