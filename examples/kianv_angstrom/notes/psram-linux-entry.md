# FPGA 配置完成后，Linux 从哪开始执行

**CPU 从 PSRAM 的 `0x805f0000` 执行 KianV 的 SBI 固件。** 固件准备好设备树地址，再跳到 `0x80000000` 执行 Linux。换入 Linux 位流前，四份文件都要已在 U6 里。检查日志时，看到设备树里的板名和 `SBI specification v0.3 detected`，表示至少走到了内核识别板卡和固件的阶段。 [实板启动日志](jtag-boot-console.md#实板输出摘录)

```sh
rg -a 'Linux version|Machine model|SBI specification' build/kianv-angstrom/psram/boot.log
```

## 镜像地址怎样对上

电脑上传时填的是芯片内的偏移。CPU 把整颗 U6 放在 `0x80000000` 到 `0x807fffff` 的 8 MiB 地址范围，所以 CPU 地址等于 `0x80000000 + 偏移`。

| U6 内偏移 | CPU 物理地址 | 放入的文件 | 装载器允许的最大文件大小 |
| --- | --- | --- | ---: |
| `0x000000` | `0x80000000` | Linux `Image` | `0x5f0000`（5.9375 MiB） |
| `0x5f0000` | `0x805f0000` | `sbi.bin` | `0x10000`（64 KiB） |
| `0x600000` | `0x80600000` | `rootfs.romfs` | `0x120000`（1,152 KiB） |
| `0x7f0000` | `0x807f0000` | `ram.dtb` | `0x10000`（64 KiB） |

设备树把 SBI 的 64 KiB 和 ROMFS 的 1,152 KiB 标成保留内存，Linux 不会把它们分给别的用途。文件系统还有一个额外的只读访问地址。 [设备树](../psram/ram.dts) · [PSRAM 装载地址](../psram/boot.py) · [ROMFS 的只读地址](romfs-in-psram.md)

## 从复位到内核的三步

1. **设置复位地址。** Linux 位流打开 `PSRAM_BOOT`，把 CPU 的 `RESET_PC` 设为 `0x805f0000`。机器模式异常入口在 `0x805f0040`。启动固件的链接脚本也把 `_start` 和异常向量放到这两个位置。 [SoC 地址补丁](../psram/patches/rtl.patch) · [SBI 链接与入口补丁](../psram/patches/sbi.patch)
2. **启动 SBI。** 一小段汇编设置固件的栈并清零 BSS。`machine_init()` 给 Linux 准备 `a0=0`（CPU 的 hart ID）、`a1=0x807f0000`（设备树地址）。CPU 用 `mret` 进入运行内核的状态，从 `0x80000000` 取指。 [上游固件入口](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_bios_entry.S) · [本板固件改动](../psram/patches/sbi.patch)
3. **由内核使用 SBI 服务。** 设备树是交给 Linux 的硬件说明，包含内存范围、CPU 信息和启动参数。SBI 是 RISC-V 内核向底层固件请求服务的接口，这里用来设定定时器和发送早期控制台字符。Linux 遇到需要固件协助的特权操作时，也会进入机器模式处理。 [设备树](../psram/ram.dts) · [SBI 调用实现](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_sbi.c) · [Sv32 软件查页表](sv32-software-page-walk.md)
