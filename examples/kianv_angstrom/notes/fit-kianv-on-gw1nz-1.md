# 32 位 KianV CPU 怎样装进 GW1NZ-LV1

**KianV 让同一个 2 位运算电路分次处理 32 位数据。** 寄存器等小数组放进块 RAM，取指和数据访存直接走 PSRAM。这份实板位流用了 1,148 个 LUT4、424 个触发器和全部 4 块 RAM，逻辑容量还剩 4 个 LUT 位点。

在工程根目录查看自己构建的资源报告。需要重建时先运行 `make EXAMPLE=kianv_angstrom psram`。

```sh
rg 'LUT4:|DFF:|BSRAM:' build/kianv-angstrom/psram/linux-pnr.log
```

## 同一小块电路做 16 次

可以把 32 位加法想成竖式加法。硬件先算最低的 2 位，记住进位，再算后面 2 位。一个 32 位字有 16 段。上游 iCEstick 的数据通路宽 8 位，Tang Nano 1K 选了 `DATAPATH_WIDTH=2`，寄存器的读写和部分移位也分段进行。程序看到的寄存器和地址仍是 32 位。每条指令的总耗时还包括取指、译码、访存等步骤。 [板级配置补丁](../patches/tangnano1k-image.patch) · [PSRAM 版顶层](../psram/rtl/tiny_trace_top.sv) · [上游分段执行单元](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/rtl/cpu/execution_unit.sv)

## 把存储和部分特权操作挪出逻辑阵列

- 在综合网表 `build/kianv-angstrom/psram/linux-synth.json` 中，寄存器文件占一块 RAM，地址翻译缓存（TLB）的两组数组占两块，机器计时器占一块。`guarded_sram.sv` 用 Gowin 的 `SDPX9B` 适配一读一写的接口。同拍读写同一地址时，它把刚写入的数据直接送给读端。 [块 RAM 封装](../psram/rtl/guarded_sram.sv)
- 取指和普通数据读写绕过上游的统一缓存。桥接电路一次发起一个 32 位字的访问，把四线总线上收到的八个半字节拼回一个字。这样省下缓存数据和标签的存储，程序执行时要频繁等 PSRAM。 [访存桥接](../rtl/unified_cache_bypass.sv)
- 地址翻译保留专用的硬件 TLB。缺项时，固件读取页表并回填，省下专用的硬件查表电路。 [Sv32 软件查页表](sv32-software-page-walk.md)
- 综合时用 `abc-area.script` 做面向面积的 LUT 映射。`pair-flops.py` 对还没有可配对 LUT 的触发器补一个直通 LUT，给 Gowin 布局布线工具做局部配对。补入的 LUT 也计入最终报告。 [构建规则](../psram/Makefile) · [ABC 脚本](../scripts/abc-area.script) · [触发器配对脚本](../scripts/pair-flops.py)

## 资源以布线报告为准

| 资源 | GW1NZ-LV1 容量 | 实板 PSRAM 启动位流 | 外接 NOR 启动位流 |
| --- | ---: | ---: | ---: |
| 4 输入查找表（LUT4） | 1,152 | 1,148 | 1,094 |
| 触发器 | 864 | 424 | 380 |
| 块 RAM | 4 块，共 9 KiB | 4 块 | 4 块 |

外接 NOR 版的资源用量见 `build/kianv-angstrom/tangnano1k-pnr.log`。PSRAM 版包含 JTAG 读日志用的引脚信号，实板 CPU 由 27 MHz 晶振四分频得到 6.75 MHz。外接 NOR 版已通过位流加载，外接 NOR 启动待实测。 [Sipeed 板卡规格](https://wiki.sipeed.com/hardware/zh/tang/Tang-Nano-1K/Nano-1k.html) · [PSRAM 版启动日志](jtag-boot-console.md#实板输出摘录)
