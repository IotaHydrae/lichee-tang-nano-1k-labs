# 怎样构建和验证外接 NOR 启动版

**外接 NOR 版从 3.3 V QPI NOR 读取内核，U6 继续作运行内存。** 完整镜像已在仿真中进入 BusyBox。实板已验证 FPGA 位流加载，外接 NOR 启动和排针 UART 双向通信待验证。已在实板验证的 USB 启动入口见例程说明。[例程 README](../README.md)

## 构建与自检

在工程根目录运行。位流和镜像默认生成在 `build/kianv-angstrom/`。构建依赖见例程 README，自检仿真还需要支持 `--timing` 的 Verilator 和 C++ 编译器，实测使用 Verilator 5.032。

| 命令 | 用途 |
| --- | --- |
| `make EXAMPLE=kianv_angstrom` | 生成外接 NOR 版 `tangnano1k.fs` |
| `make EXAMPLE=kianv_angstrom sim` | 模拟 QPI 和 UART，自检通过时输出 `SP` |
| `make EXAMPLE=kianv_angstrom smoke` | 生成自检位流 `smoke.fs` |
| `make EXAMPLE=kianv_angstrom load-smoke` | 临时加载自检位流，U6 测试通过后亮绿灯 |
| `make EXAMPLE=kianv_angstrom image` | 生成 8 MiB 镜像 `tangnano1k-nor.bin` |
| `make EXAMPLE=kianv_angstrom sim-linux` | 模拟完整镜像，等待 `BusyBox ROMFS ready` |
| `make EXAMPLE=kianv_angstrom load` | 临时加载外接 NOR 版 FPGA 位流 |

完整 Linux 仿真包含 NOR、PSRAM 和 UART 的引脚波形，在测试主机上耗时数十分钟。`LINUX_TIMEOUT_MS` 的单位是模拟毫秒，默认 `600000`。[构建规则](../Makefile) · [时钟节拍对比](linux-boot-timer.md)

## NOR 和 UART 接线

NOR 需要至少 8 MiB，支持 `38h` 进入 QPI，以及 `FFh`、`C0h`、`0Bh`。上游在 iCEstick 上验证的 Tiny Tapeout QSPI PMOD 使用 Winbond NOR，JEDEC ID 为 `EF 70 18`。用外部编程器把 `tangnano1k-nor.bin` 从偏移 `0x000000` 写入并读回校验，再确认芯片的 QE 位已开启。[上游接线与实测芯片](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/boards/icestick/README.md)

| 外设信号 | 板上排针 | FPGA 引脚 |
| --- | --- | ---: |
| NOR CS# | P1.6 | 18 |
| NOR SCK | P1.7 | 22 |
| NOR DQ0 | P2.12 | 40 |
| NOR DQ1 | P2.9 | 39 |
| NOR DQ2 | P2.10 | 38 |
| NOR DQ3 | P2.11 | 41 |
| NOR 3.3 V | P2.16 或 P2.17 | |
| NOR、串口 GND | P2.18 或 P2.19 | |
| USB 转串口 TX → FPGA RX | P1.3 | 15 |
| USB 转串口 RX ← FPGA TX | P1.4 | 16 |

NOR 和 U6 共用四根数据线，各自有片选。UART 是 3.3 V、115200 8N1。串口接通后可以用 `tio -b 115200 -o 30 /dev/ttyUSBX` 观察输出，再运行 `make EXAMPLE=kianv_angstrom load`。[引脚约束](../constraints/tangnano1k.cst) · [板卡原理图](https://dl.sipeed.com/shareURL/TANG/Nano%201K/2_Schematic)

## 验证记录

- 外接 NOR 版和自检位流重建后逐字节一致。KianV 实板自检通过了字节、半字、整字、页边界、8 MiB 末端和从 PSRAM 取指的检查。[U6 接口笔记](ly68l6400-qpi.md)
- 8 MiB NOR 镜像重新编译了 12 Hz 内核，复用了已有的 BusyBox ROMFS。引脚级仿真挂载了只读 ROMFS，运行 `/init`，串口打印 `uname -a` 的结果和 `BusyBox ROMFS ready`。同一个镜像在内存模型中继续跑到了 BusyBox 的 `#`。
- 外接 NOR 版 FPGA 位流通过了 JTAG 下载和 CRC 校验。实板外接 NOR 启动和排针 UART 双向通信待验证。
