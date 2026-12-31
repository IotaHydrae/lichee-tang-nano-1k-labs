// SPDX-License-Identifier: Apache-2.0

module unified_cache (
    input  logic        clk_i,
    input  logic        reset_n_i,
    input  logic        valid_i,
    input  logic [24:0] addr_i,
    input  logic [3:0]  wstrb_i,
    output logic        ready_o,
    output logic [31:0] rdata_o,
    output logic        mem_valid_o,
    input  logic        mem_ready_i,
    output logic [24:0] mem_addr_o,
    output logic [2:0]  burst_words_minus_one_o,
    input  logic        nibble_valid_i,
    input  logic [2:0]  nibble_index_i,
    input  logic [3:0]  dq_i
);
    logic [31:0] read_shift;
    logic read_ready;
    wire write_request = |wstrb_i;

    assign ready_o = write_request ? mem_ready_i : read_ready;
    assign mem_valid_o = valid_i && !ready_o;
    assign mem_addr_o = addr_i;
    assign burst_words_minus_one_o = 3'd0;
    assign rdata_o = {read_shift[7:0], read_shift[15:8], read_shift[23:16], read_shift[31:24]};

    always_ff @(posedge clk_i) begin
        // The controller numbers the nibbles 1, 0, 3, 2, 5, 4, 7, 6.
        read_ready <= reset_n_i && nibble_valid_i && nibble_index_i == 3'd6;
        if (nibble_valid_i) read_shift <= {read_shift[27:0], dq_i};
    end
endmodule
