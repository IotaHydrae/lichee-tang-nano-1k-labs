# PSRAM self-test / PSRAM 读写自检

Tests a 3.3 V, 8 MiB Lyontek LY68L6400-series chip soldered to the U6 pads on the Tang Nano 1K (6100).

适用于 Tang Nano 1K（6100）U6 焊盘上加装的 3.3 V、8 MiB Lyontek LY68L6400 系列 PSRAM。

Run from the repository root. The test runs once after loading and holds the result on the RGB LED until reload or power-off.

在工程根目录运行。加载后自动测试一次，RGB 灯保留结果，直到重新加载或断电。

```sh
make EXAMPLE=psram_test sim
make EXAMPLE=psram_test load
```

| LED / 灯色 | Result / 结果 |
| --- | --- |
| Blue / 蓝 | Testing / 正在测试 |
| Green / 绿 | ID and all reads and writes passed / ID 和读写全部通过 |
| Red / 红 | ID or KGD mismatch, expected `0D 5D` / ID 或 KGD 不符，期望 `0D 5D` |
| Yellow / 黄 | Single-line SPI readback mismatch / 单线 SPI 回读不符 |
| Magenta / 紫 | Quad read failed / 四线读失败 |
| Cyan / 青 | Quad write failed / 四线写失败 |
| White / 白 | Quad read and write failed / 四线读写均失败 |

The test samples 32 addresses across all 23 address bits, including page boundaries and `0x7F_FFFF`, at about 6.75 MHz. It uses single-line writes to check quad reads and single-line reads to check quad writes.

例程以约 6.75 MHz 抽测 32 个地址，覆盖 23 个地址位、页边界附近和最高地址 `0x7F_FFFF`。四线读用单线写过的数据检查，四线写用单线读回检查。

On the test board, 60 direct reloads passed. Switching from the KianV smoke test passed 59 of 60 times, with one quad read failure. Earlier switches varied between green, white and magenta. The intermittent failure is unresolved.

实板直接重载 60 次全部通过。从 KianV 自检切回本例程 60 次，59 次绿灯、1 次紫灯。此前切换曾出现过白灯和紫灯，偶发错误原因待确认。

[U6 pin constraints / U6 引脚约束](constraints/tangnano1k.cst) · [LY68L6400 datasheet / 数据手册](https://www.lyontek.com.tw/pdf/ddr/LY68L6400-1.2.pdf) · [Sipeed schematic / 原理图](https://dl.sipeed.com/shareURL/TANG/Nano%201K/2_Schematic)
