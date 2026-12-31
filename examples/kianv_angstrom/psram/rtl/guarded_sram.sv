// Based on the KianV Ångström SRAM wrapper by Hirosh Dabui.
// SPDX-License-Identifier: Apache-2.0
module sram_1r1w #(
    parameter integer WIDTH = 8,
    parameter integer DEPTH = 256,
    parameter integer LANES = 1,
    localparam integer ADDR_BITS = $clog2(DEPTH),
    localparam integer LANE_WIDTH = WIDTH / LANES
) (
    input logic clk_i,
    input logic read_i,
    input logic [LANES-1:0] write_i,
    input logic [ADDR_BITS-1:0] read_addr_i,
    input logic [ADDR_BITS-1:0] write_addr_i,
    input logic [WIDTH-1:0] wdata_i,
    output logic [WIDTH-1:0] rdata_o
);
    if (LANES == 1 && WIDTH <= 36 && DEPTH <= (WIDTH <= 18 ? 1024 : 512)) begin : hardware_ram
        // Small Gowin parts lack narrow true dual-port modes. The 18-bit
        // simple dual-port primitive fits each of KianV's narrow arrays.
        localparam int PHYSICAL_WIDTH = WIDTH <= 18 ? 18 : 36;
        localparam int ADDRESS_SHIFT = WIDTH <= 18 ? 4 : 5;
        localparam logic [13:0] BYTE_ENABLES = WIDTH <= 18 ? 14'h0003 : 14'h000f;
        wire [35:0] word_out;
        wire same_address = write_i[0] && read_addr_i == write_addr_i;
        localparam int INUSE_WIDTH = DEPTH > 512 ? 9 : PHYSICAL_WIDTH;
        localparam int ADDR_SHIFT = DEPTH > 512 ? 3 : ADDRESS_SHIFT;
        localparam logic [13:0] WRITE_MASK = DEPTH > 512 ? 14'h0000 : BYTE_ENABLES;
        wire [13:0] physical_write = (14'(write_addr_i) << ADDR_SHIFT) | WRITE_MASK;
        wire [13:0] physical_read = 14'(read_addr_i) << ADDR_SHIFT;
        logic bypass_read;
        logic [WIDTH-1:0] bypass_data;
        always_ff @(posedge clk_i) begin
            if (read_i) bypass_read <= same_address;
            if (read_i && same_address) bypass_data <= wdata_i;
        end
        SDPX9B #(
            .READ_MODE(1'b0), .BIT_WIDTH_0(INUSE_WIDTH), .BIT_WIDTH_1(INUSE_WIDTH),
            .BLK_SEL_0(3'b000), .BLK_SEL_1(3'b000), .RESET_MODE("SYNC")
        ) memory (
            .DO(word_out), .DI(36'(wdata_i)),
            .BLKSELA(3'b000), .BLKSELB(3'b000),
            .ADA(physical_write), .ADB(physical_read),
            .CLKA(clk_i), .CLKB(clk_i), .CEA(write_i[0]), .CEB(read_i && !same_address),
            .OCE(1'b1), .RESETA(1'b0), .RESETB(1'b0)
        );
        assign rdata_o = bypass_read ? bypass_data : word_out[WIDTH-1:0];
    end else begin : regular_ram
        (* ram_style = "block", no_rw_check *) logic [WIDTH-1:0] mem[0:DEPTH-1];
        always_ff @(posedge clk_i) begin
            if (read_i) rdata_o <= mem[read_addr_i];
            for (int n = 0; n < LANES; n++) begin
                if (write_i[n])
                    mem[write_addr_i][n*LANE_WIDTH+:LANE_WIDTH] <= wdata_i[n*LANE_WIDTH+:LANE_WIDTH];
            end
        end
    end
endmodule
