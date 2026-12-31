# USB JTAG 怎样把 Linux 镜像装进 PSRAM

**电脑每次给 FPGA 换入一个临时写入电路，带着最多 8,184 字节的数据。** 电路自己写入 U6，再逐字读回来比较。所有块通过后，电脑才换入运行 Linux 的位流。FPGA 换位流时 U6 仍通电，所以已写好的数据能接着用。 [装载脚本](../psram/boot.py) · [板端写入电路](../psram/rtl/psram_stage.sv)

接板后用 `make EXAMPLE=kianv_angstrom psram-boot` 完整启动。这条命令会重传镜像并启动 FPGA。检查最近的写入进度时，读下面的日志即可。

```sh
tail -n 6 build/kianv-angstrom/psram/upload.log
```

正常完成时，最后一项是 `ram.dtb 1/1 0x7f0000`，对应的四次 `RGB_N` 采样均为 `101`。

## 每块数据怎样放进位流

```mermaid
flowchart LR
    image[电脑上的镜像] --> pack[把一块数据填入位流的块 RAM]
    pack --> load[通过 USB JTAG 加载 FPGA]
    load --> write[板端写入 U6 并读回比较]
    write --> verify[电脑读取 RGB 状态]
```

分块电路里有一个 2,048 × 32 位的片内数组，共 8,192 字节。数组的前两个 32 位字是 U6 内的起始偏移和数据字数，剩下 `2,046 × 4 = 8,184` 字节装数据。主机按小端 32 位字填充，文件尾不足一字时补零。 [位流打包函数](../psram/boot.py) · [负载数组](../psram/rtl/psram_stage.sv)

这个数组在布线时已经分到 4 块 RAM。`pack_chunk()` 改的是这些块的 `INIT_RAM_*` 初始数据，再由 `gowin_pack` 生成位流。每块复用同一份布线结果。主机并行准备后续位流，实际 JTAG 加载和回读按顺序进行。 [分块装载器构建规则](../psram/Makefile) · [装载脚本](../psram/boot.py)

## 为什么要检查两次

1. `openFPGALoader` 下载位流后报 `CRC check: Success`，表示 FPGA 的这次配置通过检查。
2. 板端电路写完回到块首，通过 QPI 按 32 位字和原数据逐项比较。绿色低有效，`RGB_N=101` 代表绿灯亮。主机用 OpenOCD 连读四次状态，需要四次一致，单块最多尝试三次。 [板端状态机](../psram/rtl/psram_stage.sv) · [JTAG 状态读取配置](../psram/sample.cfg)

2026-12-30 的单命令实板复跑约 5 分钟完成写入，内核 412 块、SBI 1 块、ROMFS 144 块、设备树 1 块，共 558 块，全部首轮回读通过。这个数字随镜像大小变化。

两类位流都用 `--write-sram` 临时加载到 FPGA。Linux 运行中会改写内核的可写区，掉电也会清除 U6 中的数据。因此这个入口每次都重传四份文件。 [PSRAM 启动入口](psram-linux-entry.md)
