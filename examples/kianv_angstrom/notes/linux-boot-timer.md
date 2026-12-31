# 为什么 KianV 的 Linux 把内核节拍降到 12 Hz

**在这颗小 CPU 上，少处理定时中断能给启动留出更多执行时间。** 外接 NOR 版的同一个内存模型中，30 Hz 配置跑到第一条用户态指令需要约 53.20 亿个 CPU 周期，12 Hz 配置需要约 14.25 亿个周期。实板 PSRAM 版沿用了 12 Hz 配置。

构建镜像后，在工程根目录核对内核节拍配置。第一条用户态指令是下文仿真对比的终点。

```sh
rg '^CONFIG_HZ(=|_12=|_30=)' build/kianv-angstrom/upstream/build/linux-7.4/.config
```

## 为什么会少做工作

内核节拍是 Linux 定期处理时间与调度事务的频率。KianV 的定时中断要先进入机器模式固件，再交给 Linux。2 位多拍 CPU 和外置 PSRAM 让这条路径相对昂贵。把周期性节拍从 30 Hz 降到 12 Hz，名义节拍间隔从约 33.3 ms 增为 83.3 ms，减少了启动时抢占 CPU 的机会，代价是依赖节拍的计时颗粒度变粗。 [定时陷入处理](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_trap.c) · [内核配置补丁](../patches/tangnano1k-image.patch)

`clocksource=jiffies` 让内核以节拍计数作时间基准，硬件定时器仍负责触发中断。两份对比日志都使用 `clocksource=jiffies`，用仿真器记录的 CPU 周期比较启动工作量，避免用内核方括号里的时间戳估算实际用时。 [PSRAM 版设备树](../psram/ram.dts)

## 仿真和实板怎么对照

| 内核配置 | 第一条用户态指令的 PC | 内存模型实测 CPU 周期 |
| --- | --- | ---: |
| 30 Hz | `0x000100f8` | 5,320,010,505 |
| 12 Hz | `0x000100f8` | 1,425,087,582 |

这组数字以外接 NOR 设计的内存模型为基准。实板用 6.75 MHz CPU、真实 PSRAM 和 200 baud 日志，从换入位流到 `#` 约 12 分钟，终点是 BusyBox 提示符。实板尚无 30 Hz 和 12 Hz 两版的同条件对照。 [实板日志判据](jtag-boot-console.md#实板输出摘录)
