// Based on KianV Ångström by Hirosh Dabui, copyright 2026.
// SPDX-License-Identifier: Apache-2.0

module tangnano1k_kianv_top #(
    parameter integer DATAPATH_WIDTH = 2,
    parameter bit SMOKE = 0,
    parameter BOOT_ROM_HEX = "smoke.hex"
) (
    input  logic clk,
    input  logic uart_rx,
    output logic uart_tx,
    output wire led_r_n,
    output wire led_g_n,
    output wire led_b_n,
    output logic psram_sck = 1'b0,
    output wire psram_ce_n,
    output wire nor_sck,
    output wire nor_ce_n,
    inout  wire [3:0] psram_dq
);
    logic [1:0] clock_div = 0;
    wire cpu_clk = clock_div[1];
    logic [2:0] reset_release = 3'b000;
    logic reboot_req, halted, sclk_en;
    logic [2:0] smoke_status;
    logic [3:0] select_n, chip_select_n, dq_in, dq_out, dq_oe;
    wire reset_n = &reset_release;

    // Use the 27 MHz oscillator to place QSPI edges between CPU clock edges.
    // The CPU changes DQ/CS on its rising edge, then samples the previous
    // read nibble before the flash advances DQ on the next SCK falling edge.
    always_ff @(posedge clk) clock_div <= clock_div + 1'b1;
    always_ff @(negedge clk) psram_sck <= ~cpu_clk & sclk_en;

    always_ff @(posedge cpu_clk) begin
        if (reboot_req) reset_release <= 3'b000;
        else reset_release <= {reset_release[1:0], 1'b1};
    end

    wire [31:0] debug_pc, debug_address, debug_insn;
    wire [4:0] debug_cause;
    wire [3:0] debug_state;
    wire debug_machine;
    logic [22:0] trace_divider = 0;
    always_ff @(posedge clk) trace_divider <= trace_divider + 1'b1;
    wire [4:0] position = trace_divider[22:18];
    logic [15:0] frame;
    always_ff @(posedge trace_divider[17]) begin
        if (position == 31) frame <= {halted, debug_machine, debug_state, debug_pc[11:2]};
        else frame <= {1'b0, frame[15:1]};
    end
    assign led_g_n = ~trace_divider[17];
    assign led_r_n = position >= 16 ? (position == 31) : frame[0];
    assign led_b_n = uart_tx;
    assign psram_ce_n = chip_select_n[0];
    assign nor_ce_n = chip_select_n[2];
    // Pin 6 goes to U6. Duplicate SCK on a header pin for the external NOR.
    assign nor_sck = psram_sck;

    kianv_angstrom_soc #(
        .CLK_HZ(6_750_000),
        .UART_BAUD(200),
        .DATAPATH_WIDTH(DATAPATH_WIDTH),
        .SECOND_PSRAM(0),
        .PSRAM_READ_EB(1),
        .BOOT_NOR(0),
        .PSRAM_BOOT(1),
        .MTIME_TAP_BIT(15),
        .BOOT_ROM_WORDS(SMOKE ? 256 : 0),
        .BOOT_ROM_HEX(BOOT_ROM_HEX)
    ) soc (
        .clk_i(cpu_clk),
        .reset_n_i(reset_n),
        .rx_i(uart_rx),
        .tx_o(uart_tx),
        .halted_o(halted),
        .sclk_en_o(sclk_en),
        .mtime_tap_o(),
        .debug_pc, .debug_address, .debug_insn, .debug_cause, .debug_state, .debug_machine,
        .reboot_req_o(reboot_req),
        .cs_n_o(select_n),
        .config_miso_i(1'b1),
        .config_cs_n_o(smoke_status[2]),
        .config_sclk_o(smoke_status[1]),
        .config_mosi_o(smoke_status[0]),
        .dq_i(dq_in),
        .dq_o(dq_out),
        .dq_oe_o(dq_oe)
    );

    qspi_pads pads (
        .clk_i(cpu_clk),
        .reset_n_i(reset_n),
        .sclk_en_i(1'b0),
        .sclk_o(),
        .select_n_i(select_n),
        .dq_out_i(dq_out),
        .dq_oe_i(dq_oe),
        .cs_n_o(chip_select_n),
        .dq_in_o(dq_in),
        .dq_io(psram_dq)
    );

endmodule
