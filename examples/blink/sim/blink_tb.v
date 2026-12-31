`timescale 1ns/1ps

module blink_tb;
    localparam integer HALF_PERIOD_CYCLES = 5;

    reg clk = 1'b0;
    reg expected_red_n = 1'b1;
    wire led_r_n;
    wire led_g_n;
    wire led_b_n;

    blink #(.HALF_PERIOD_CYCLES(HALF_PERIOD_CYCLES)) dut (
        .clk(clk),
        .led_r_n(led_r_n),
        .led_g_n(led_g_n),
        .led_b_n(led_b_n)
    );

    always #5 clk = ~clk;

    task check_leds(input expected_red);
        if ({led_r_n, led_g_n, led_b_n} !== {expected_red, 2'b11})
            $fatal(1, "Expected RGB outputs %b11, got %b%b%b",
                   expected_red, led_r_n, led_g_n, led_b_n);
    endtask

    initial begin
        #1;
        check_leds(expected_red_n);
        repeat (4) begin
            repeat (HALF_PERIOD_CYCLES - 1) begin
                @(negedge clk);
                check_leds(expected_red_n);
            end
            @(negedge clk);
            expected_red_n = ~expected_red_n;
            check_leds(expected_red_n);
        end
        $display("PASS: red LED toggles on time, green and blue stay off");
        $finish;
    end
endmodule
