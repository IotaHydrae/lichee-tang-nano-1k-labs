`timescale 1ns/1ps

module kianv_tb;
    import kianv_angstrom_pkg::*;

    logic clk = 0;
    always #18.519 clk = ~clk;

    wire uart_tx, led_r_n, psram_sck, psram_ce_n, nor_sck, nor_ce_n;
    wire [3:0] dq;
    tangnano1k_kianv_top dut (
        .clk(clk), .uart_rx(1'b1), .uart_tx(uart_tx), .led_r_n(led_r_n),
        .led_g_n(), .led_b_n(),
        .psram_sck(psram_sck), .psram_ce_n(psram_ce_n),
        .nor_sck(nor_sck), .nor_ce_n(nor_ce_n), .psram_dq(dq)
    );
    qpi_model ram (.ce_n(psram_ce_n), .sck(psram_sck), .dq(dq));
    qpi_model #(.IS_NOR(1)) flash (.ce_n(nor_ce_n), .sck(nor_sck), .dq(dq));

    string nor_path, expected;
    int offset, image_file, image_size, nread;
    initial begin
        if (!$value$plusargs("nor=%s", nor_path)) $fatal(1, "Pass +nor=<binary>");
        if (!$value$plusargs("offset=%h", offset)) offset = 0;
        if (!$value$plusargs("expect=%s", expected)) expected = "SP\n";
        image_file = $fopen(nor_path, "rb");
        if (image_file == 0 || $fseek(image_file, 0, 2) != 0)
            $fatal(1, "Cannot open %s", nor_path);
        image_size = $ftell(image_file);
        if (image_size <= 0 || offset < 0 || offset + image_size > $size(flash.memory))
            $fatal(1, "NOR image outside 8 MiB");
        $rewind(image_file);
        nread = $fread(flash.memory, image_file, offset, image_size);
        $fclose(image_file);
        if (nread != image_size) $fatal(1, "Short read of %s", nor_path);
    end

    always @(posedge dut.cpu_clk)
        if (dut.reset_n && !psram_ce_n && !nor_ce_n) $fatal(1, "PSRAM and NOR selected together");

    // Receive 115200 baud UART on the pin rather than reading peripheral internals.
    localparam time BIT_TIME_NS = 8_681;
    int matched = 0;
    always begin : receive_uart
        byte value;
        @(negedge uart_tx);
        #(BIT_TIME_NS * 3 / 2);
        for (int i = 0; i < 8; i++) begin
            value[i] = uart_tx;
            #BIT_TIME_NS;
        end
        if (!uart_tx) $fatal(1, "UART stop bit invalid");
        $write("%c", value);
        if (value == 8'h0a) $fflush();
        if (value == expected[matched]) matched++;
        else matched = (value == expected[0]) ? 1 : 0;
        if (matched == expected.len()) begin
            $display("\nPASS: received expected UART output");
            $finish;
        end
    end

    int timeout_ms;
    initial begin
        if (!$value$plusargs("timeout_ms=%d", timeout_ms)) timeout_ms = 10;
        if (timeout_ms <= 0) $fatal(1, "timeout_ms must be positive");
        repeat (timeout_ms) #1ms;
        $fatal(1, "UART timeout, halted=%b PC=%h bus=%h cause=%h",
               !led_r_n, dut.soc.cpu.pc, dut.soc.paddr, dut.soc.cpu.controller.trap_cause_o);
    end

    // Sample progress without printing every instruction on a long boot.
    int progress_ms;
    bit trace_progress;
    int unsigned kernel_steps, machine_steps, timer_traps, tlb_misses, other_traps;
    logic [31:0] last_trap_pc, last_trap_insn;
    logic [4:0] last_trap_cause;

    always @(posedge dut.cpu_clk) if (trace_progress && dut.reset_n && !dut.halted) begin
        if (dut.soc.cpu.controller.trap_requested) begin
            last_trap_pc <= dut.soc.cpu.pc;
            last_trap_insn <= dut.soc.cpu.insn;
            last_trap_cause <= dut.soc.cpu.controller.trap_reason;
            case (dut.soc.cpu.controller.trap_reason)
                TIMER_IRQ: timer_traps <= timer_traps + 1;
                FETCH_MISS, LOAD_MISS, STORE_MISS: tlb_misses <= tlb_misses + 1;
                default: other_traps <= other_traps + 1;
            endcase
        end
        if (dut.soc.cpu.control.state == ADVANCE_PC && dut.soc.cpu.control.last_slice) begin
            if (dut.soc.machine_mode) machine_steps <= machine_steps + 1;
            else kernel_steps <= kernel_steps + 1;
        end
    end

    initial if ($value$plusargs("progress_ms=%d", progress_ms)) begin
        if (progress_ms <= 0) $fatal(1, "progress_ms must be positive");
        trace_progress = 1;
        forever begin
            repeat (progress_ms) #1ms;
            $display("\n[progress] %0d ms  halt=%b M=%b PC=%h insn=%h bus=%h state=%0d",
                     $time / 1ms, dut.halted, dut.soc.machine_mode, dut.soc.cpu.pc,
                     dut.soc.cpu.insn, dut.soc.paddr, dut.soc.cpu.control.state);
            $display("[progress] steps SU=%0d M=%0d  traps timer=%0d tlb=%0d other=%0d last=%0d@%h/%h",
                     kernel_steps, machine_steps, timer_traps, tlb_misses, other_traps,
                     last_trap_cause, last_trap_pc, last_trap_insn);
            $fflush();
        end
    end
endmodule
