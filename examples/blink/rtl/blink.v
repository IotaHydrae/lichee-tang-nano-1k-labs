`timescale 1ns/1ps

module blink #(
    // 27 MHz 时钟计数 13,500,000 次，经过半秒。
    parameter integer HALF_PERIOD_CYCLES = 13_500_000
)(
    input  wire clk,
    output wire led_r_n,
    output wire led_g_n,
    output wire led_b_n
);
    localparam integer COUNTER_WIDTH =
        (HALF_PERIOD_CYCLES > 1) ? $clog2(HALF_PERIOD_CYCLES) : 1;
    localparam [COUNTER_WIDTH-1:0] LAST_COUNT = HALF_PERIOD_CYCLES - 1;

    reg [COUNTER_WIDTH-1:0] counter = 0;
    reg red_on = 1'b0;

    always @(posedge clk) begin
        if (counter == LAST_COUNT) begin
            counter <= 0;
            red_on <= ~red_on;
        end else begin
            counter <= counter + 1'b1;
        end
    end

    // 板载 RGB 灯是共阳极，输出 0 时点亮。
    assign led_r_n = ~red_on;
    assign led_g_n = 1'b1;
    assign led_b_n = 1'b1;
endmodule
