module psram_stage #(parameter bit TRACE = 0, parameter bit SLOW = 0) (
    input wire clk,
    output wire led_r_n, led_g_n, led_b_n,
    output wire nor_ce_n,
    output logic psram_sck = 0,
    output wire psram_ce_n,
    inout wire [3:0] psram_dq
);
    localparam int DATA_WORDS = 2046;
    (* ram_style = "block" *) logic [31:0] payload [0:DATA_WORDS+1];
    initial $readmemh("payload.hex", payload);

    logic cpu_clk = 0;
    logic [12:0] startup = 0;
    wire reset_n = startup[12];
    logic [10:0] index = 0;
    wire [10:0] rom_index = phase == READ_BASE ? 11'd0 : index;
    logic [31:0] word_to_store;
    logic [22:0] address;
    logic [10:0] last_index;
    typedef enum logic [3:0] {
        READ_BASE, TAKE_BASE, TAKE_COUNT, FETCH_WORD, TRANSFER,
        NEXT_WORD, REWIND, PASSED, FAILED, SETTLE_BASE, SETTLE_COUNT, SETTLE_WORD
    } phase_t;
    phase_t phase = READ_BASE;
    logic writing = 1;
    logic failed_header = 0;
    wire [3:0] wstrb = writing ? 4'hf : 4'h0;
    wire valid = phase == TRANSFER;
    wire ready, mem_valid, mem_ready, nibble_valid, sclk_en;
    wire [24:0] mem_addr;
    wire [2:0] burst, nibble_index;
    wire [31:0] read_data;
    wire [3:0] select_n, chip_enable_n, dq_in, dq_out, dq_oe;

    if (SLOW) begin : slow_clock
        logic [1:0] divide = 0;
        always_ff @(posedge clk) divide <= divide + 1'b1;
        always_comb cpu_clk = divide[1];
    end else begin : normal_clock
        always_ff @(posedge clk) cpu_clk <= ~cpu_clk;
    end
    always_ff @(negedge clk) psram_sck <= ~cpu_clk & sclk_en;
    always_ff @(posedge cpu_clk) begin
        if (!reset_n) startup <= startup + 1'b1;
        word_to_store <= payload[rom_index];
        if (reset_n) case (phase)
            READ_BASE: begin index <= 0; phase <= SETTLE_BASE; end
            SETTLE_BASE: phase <= TAKE_BASE;
            TAKE_BASE: begin
                address <= word_to_store[22:0];
                writing <= writing && !word_to_store[31];
                index <= 1;
                phase <= SETTLE_COUNT;
            end
            SETTLE_COUNT: phase <= TAKE_COUNT;
            TAKE_COUNT: begin
                last_index <= word_to_store[10:0] + 1'b1;
                if (word_to_store == 0 || word_to_store > DATA_WORDS) begin
                    phase <= FAILED;
                    failed_header <= 1;
                end
                else begin index <= 2; phase <= FETCH_WORD; end
            end
            FETCH_WORD: phase <= SETTLE_WORD;
            SETTLE_WORD: phase <= TRANSFER;
            TRANSFER: if (ready) begin
                if (!writing && read_data != word_to_store) phase <= FAILED;
                else if (index != last_index) phase <= NEXT_WORD;
                else if (writing) phase <= REWIND;
                else phase <= PASSED;
            end
            NEXT_WORD: begin index <= index + 1'b1; address <= address + 3'd4; phase <= FETCH_WORD; end
            REWIND: begin writing <= 0; index <= 0; phase <= READ_BASE; end
            default: ;
        endcase
    end

    assign led_r_n = phase != FAILED;
    assign led_g_n = phase != PASSED;
    if (TRACE) begin : trace_output
        logic [18:0] divider = 0;
        logic [3:0] left = 0;
        logic [3:0] next_byte = 0;
        logic [9:0] frame = '1;
        wire [127:0] report = {8'ha5, {4'b0,phase}, 4'b0, failed_header, index, 1'b0, address,
                               word_to_store, read_data, 8'h5a};
        always_ff @(posedge clk) if (phase == PASSED || phase == FAILED) begin
            if (divider != 269999) divider <= divider + 1'b1;
            else begin
                divider <= 0;
                if (left != 0) begin
                    frame <= {1'b1, frame[9:1]};
                    left <= left - 1'b1;
                end else begin
                    frame <= {1'b1, report[127 - next_byte * 8 -: 8], 1'b0};
                    left <= 10;
                    next_byte <= next_byte + 1'b1;
                end
            end
        end
        assign led_b_n = frame[0];
    end else begin : status_output
        assign led_b_n = phase == FAILED || phase == PASSED;
    end
    assign psram_ce_n = chip_enable_n[0];
    assign nor_ce_n = 1;

    unified_cache bridge (
        .clk_i(cpu_clk), .reset_n_i(reset_n), .valid_i(valid), .addr_i({2'b00,address}),
        .wstrb_i(wstrb), .ready_o(ready), .rdata_o(read_data), .mem_valid_o(mem_valid),
        .mem_ready_i(mem_ready), .mem_addr_o(mem_addr), .burst_words_minus_one_o(burst),
        .nibble_valid_i(nibble_valid), .nibble_index_i(nibble_index), .dq_i(dq_in)
    );
    qspi_memory_controller #(
        .RAM_QPI(1), .SECOND_PSRAM(0), .PSRAM_READ_EB(1), .REGISTER_DQ(1), .POWERUP_CYCLES(0)
    ) writer (
        .clk_i(cpu_clk), .reset_n_i(reset_n), .valid_i(mem_valid), .addr_i(mem_addr),
        .wdata_i(word_to_store), .wstrb_i(wstrb), .burst_words_minus_one_i(burst),
        .ready_o(mem_ready), .rdata_o(), .nibble_valid_o(nibble_valid), .nibble_index_o(nibble_index),
        .sclk_en_o(sclk_en), .cs_n_o(select_n), .dq_i(dq_in), .dq_o(dq_out), .dq_oe_o(dq_oe)
    );
    qspi_pads pads (
        .clk_i(cpu_clk), .reset_n_i(reset_n), .sclk_en_i(1'b0), .sclk_o(),
        .select_n_i(select_n), .dq_out_i(dq_out), .dq_oe_i(dq_oe), .cs_n_o(chip_enable_n),
        .dq_in_o(dq_in), .dq_io(psram_dq)
    );
endmodule
