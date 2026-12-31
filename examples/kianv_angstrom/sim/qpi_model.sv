`timescale 1ns/1ps

// Pin-level model for the commands used by this board. Read data changes
// on falling SCK, and write data is sampled on rising SCK.
module qpi_model #(
    parameter bit IS_NOR = 0
) (
    input wire ce_n,
    input wire sck,
    inout wire [3:0] dq
);
    localparam logic [7:0] READ_CMD = IS_NOR ? 8'h0b : 8'heb;
    localparam int READ_START = IS_NOR ? 12 : 14;
    byte memory [0:8*1024*1024-1];
    logic qpi = 1'b0;
    logic reset_enabled = 1'b0, ram_reset = 1'b0, nor_parameters = 1'b0;
    logic [7:0] command, payload;
    logic [23:0] address;
    logic [3:0] dout;
    logic drive = 1'b0;
    wire [3:0] delayed_data;
    wire delayed_drive;
    int edges;
    time selected_at, deselected_at = 0;

    assign #6 delayed_data = dout;
    assign #6 delayed_drive = !ce_n && drive;
    assign dq = delayed_drive ? delayed_data : 4'bzzzz;

    always @(negedge ce_n) begin
        if ($time < 150_000 || $time - deselected_at < 50 || sck !== 1'b0)
            $fatal(1, "Chip select setup or standby time violated");
        selected_at = $time;
        command = 0;
        payload = 0;
        address = 0;
        edges = 0;
    end

    always @(posedge sck) if (!ce_n) begin
        if (!qpi && edges < 8) command = {command[6:0], dq[0]};
        if (qpi) begin
            if (edges < 2) command = {command[3:0], dq};
            else if (edges < 8) address = {address[19:0], dq};
            else if (!IS_NOR && command == 8'h02) begin
                payload = {payload[3:0], dq};
                if (edges[0]) memory[int'(address) + (edges - 8) / 2] = payload;
            end
        end
        edges++;
    end

    always @(negedge sck) if (!ce_n && qpi) begin
        if (command == READ_CMD && edges >= READ_START && edges < READ_START + 8) begin
            byte data_byte;
            if (IS_NOR && !nor_parameters) $fatal(1, "NOR read parameters were never set");
            data_byte = memory[int'(address) + (edges - READ_START) / 2];
            dout = edges[0] ? data_byte[3:0] : data_byte[7:4];
            drive = 1;
        end
    end

    always @(posedge ce_n) if ($time != 0 && edges != 0) begin
        if (sck !== 1'b0 || $time - selected_at > 8_000)
            $fatal(1, "Chip select ended with active SCK or exceeded 8 us");
        drive = 0;
        deselected_at = $time;

        if (qpi) begin
            if (edges == 2 && command == (IS_NOR ? 8'hff : 8'hf5)) qpi = 0;
            else if (IS_NOR && command == 8'hc0 && edges == 4 && address[7:0] == 8'h10)
                nor_parameters = 1;
            else if (command == READ_CMD && edges != READ_START + 8)
                $fatal(1, "Wrong dummy or data count for QPI read %h: %0d", command, edges);
            else if (!IS_NOR && command == 8'h02 && !(edges inside {10, 12, 16}))
                $fatal(1, "Wrong QPI write length: %0d", edges);
            else if (command != READ_CMD && (IS_NOR || command != 8'h02))
                $fatal(1, "Unexpected QPI command %h", command);
        end else if (edges == 8) begin
            if (IS_NOR && command == 8'h38) qpi = 1;
            else if (!IS_NOR && command == 8'h66) reset_enabled = 1;
            else if (!IS_NOR && command == 8'h99 && reset_enabled) ram_reset = 1;
            else if (!IS_NOR && command == 8'h35 && ram_reset) qpi = 1;
            else $fatal(1, "Unexpected SPI startup command %h", command);
        end else if (edges != 2) $fatal(1, "Unexpected SPI startup length: %0d", edges);
    end
endmodule
