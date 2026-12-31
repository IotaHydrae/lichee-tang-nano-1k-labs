# 只有 USB-C 时怎样看到 Linux 启动日志

**FPGA 把 UART 的发送波形复制到蓝灯引脚，电脑通过 JTAG 读出这个引脚的电平并还原字符。** 运行 `make EXAMPLE=kianv_angstrom psram-boot` 时，看到 `Linux (none) 7.4.0 … riscv32 GNU/Linux`、`BusyBox ROMFS ready` 和最后的 `#`，就是脚本确认启动成功的条件。这条日志通道只读。 [实板输出摘录](#实板输出摘录)

```sh
tail -n 30 -F build/kianv-angstrom/psram/boot.log
```

## 一根 LED 线怎样变成日志

1. Linux 把早期日志交给 `earlycon=sbi`，控制台用 `hvc0`。SBI 最终把字符交给 FPGA 的串口发送器。 [设备树启动参数](../psram/ram.dts) · [SBI 调用](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_sbi.c)
2. 顶层用 `led_b_n = uart_tx` 将发送波形复制到蓝灯引脚。UART 是 200 baud，每位约 5 ms。这个速度给主机通过 USB 反复读引脚留出时间。PSRAM 版删掉了软件看到的 UART 接收状态和接收数据。 [顶层连线](../psram/rtl/tiny_trace_top.sv) · [UART 补丁](../psram/patches/rtl.patch)
3. OpenOCD 循环扫描 FPGA 的 JTAG 数据寄存器。采样脚本看到起始位后按位定时，拼出 8 位数据并校验停止位。每个解出来的字节记作一行 `uart XX`，Python 把它写入 `boot.log` 并同时送到终端。 [OpenOCD 采样配置](../psram/capture-tiny-trace.cfg) · [Python 采集入口](../psram/boot.py)

## 没有新行时看哪份文件

| 文件（位于 `build/kianv-angstrom/psram/`） | 用途 |
| --- | --- |
| `upload.log` | 上传阶段的分块回读结果 |
| `boot-load.log` | 加载 Linux 位流的结果和 CRC |
| `boot.log` | 解出的控制台字符 |
| `boot.capture.log` | OpenOCD 原始记录，包括取样计数和 CPU 状态 |

```sh
rg -a '^status ' build/kianv-angstrom/psram/boot.capture.log | tail -n 5
```

写入阶段先看 `upload.log`。`boot.log` 到开始采样时才会重建，所以启动前几分钟可能还显示上一轮输出。换入 Linux 位流后，原始记录约每 5 秒报告收到的字节数、采样错误数和最大采样间隔（单位 µs）。红绿灯线路还送出低位 PC、状态和停机标志。PC 低位持续变化表示在采样中看到 CPU 继续执行，完成判据仍是控制台里的三项标志。

采样偶尔丢字节，如果脚本报 `Boot markers missing`，对照 `boot.log` 和 `boot.capture.log` 检查丢字节或超时。`PSRAM_TIMEOUT` 控制采样窗口，默认 1,200 秒。

## 实板输出摘录

2026-12-30 的实板启动从换入位流到 `#` 约 12 分钟，期间可能几分钟没有新字符。以下是那次 `boot.log` 的末尾三行。

```text
Linux (none) 7.4.0 #1 PREEMPT Thu Jan  1 00:00:00 UTC 1970 riscv32 GNU/Linux
BusyBox ROMFS ready
#
```
