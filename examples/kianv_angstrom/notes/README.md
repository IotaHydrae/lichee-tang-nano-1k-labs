# Tang Nano 1K Linux 工程笔记

上游 KianV Ångström 在 iCEstick 的 1,280 个逻辑单元里搭出 CPU，从外接 NOR 执行内核。这个移植为 Sipeed Tang Nano 1K 适配了 Gowin 的块 RAM 和加焊在 U6 的 8 MiB PSRAM。电脑通过 USB 写入 PSRAM，CPU 从这颗内存启动 Linux 7.4.0。 [例程 README](../README.md) · [上游实现](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/README.md)

## 电路怎么搭

- 32 位 CPU 怎样挤进 GW1NZ-LV1 的 1,152 个 LUT4。 [KianV 的 FPGA 资源](fit-kianv-on-gw1nz-1.md)
- LY68L6400 用哪些引脚，SPI 怎样切成 QPI。 [U6 的四线接口](ly68l6400-qpi.md)

## Linux 怎么起来

- USB 怎样把几 MiB 镜像分块写进 U6，再逐块读回。 [JTAG 写入 PSRAM](jtag-psram-upload.md)
- FPGA 配置完成后，CPU 从哪开始执行，SBI 怎样把设备树交给 Linux。 [PSRAM 启动入口](psram-linux-entry.md)
- CPU 找不到虚拟地址的翻译时，固件怎样查页表。 [Sv32 软件查页表](sv32-software-page-walk.md)
- Linux 怎样从同一颗 PSRAM 里挂载 BusyBox 根文件系统。 [PSRAM 里的 ROMFS](romfs-in-psram.md)

## 怎么判断启动进度

- 怎样通过 USB 看到 `#`，日志没有新行时看哪里。 [JTAG 启动日志](jtag-boot-console.md)
- 为什么把内核节拍从 30 Hz 降到 12 Hz。 [Linux 启动周期](linux-boot-timer.md)
- 启动命令遇到 `libjim.so.0.82` 缺失怎样定位。 [OpenOCD 动态库故障](openocd-libjim.md)

## 外接 NOR 版

- 怎样构建外接 NOR 镜像、接线和执行自检。 [外接 NOR 启动](external-nor-boot.md)

命令默认在工程根目录运行。`build/` 下的产物和日志在本机生成，重跑会更新。
