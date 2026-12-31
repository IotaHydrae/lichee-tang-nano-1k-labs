# Linux 怎样从 PSRAM 挂载 BusyBox 根文件系统

**U6 的 `0x600000` 偏移存着包含 BusyBox 的只读文件系统镜像（ROMFS）。** Linux 通过 `0x20400000` 的只读窗口访问它，FPGA 把读取转到 U6。Linux 的 MTD ROM 驱动让内核能把这段地址当作名为 `rootfs` 的存储分区使用。看到 `BusyBox ROMFS ready` 说明镜像里的 `/init` 已经执行。 [ROMFS 设备树](../psram/ram.dts) · [实板启动日志](jtag-boot-console.md#实板输出摘录)

```sh
rg -a 'physmap-flash|rootfs|BusyBox ROMFS ready' build/kianv-angstrom/psram/boot.log
```

## 同一份数据有两个读地址

| 看到的地址 | 指向的位置 | 用途 |
| --- | --- | --- |
| U6 偏移 `0x600000` | ROMFS 镜像开头 | 主机上传的起始偏移 |
| CPU 地址 `0x80600000` | 同一个 U6 偏移 | 普通 RAM 地址，设备树把镜像所占区域保留 |
| CPU 地址 `0x20400000` | 同一个 U6 偏移 | 给内核 MTD ROM 驱动的只读窗口 |

`soc_address_map` 在 PSRAM 启动模式下，只对 `0x20400000–0x205fffff` 的数据读取做这个转接。它保留地址的低位，把芯片内偏移的 bit 21 置 1，于是窗口的开头从 `0x400000` 对应到 `0x600000`。设备树给 MTD ROM 窗口和 `rootfs` 分区各声明 2 MiB。装载器给实际 ROMFS 文件预留最多 1,152 KiB，ROMFS 自己记录有效文件系统长度。 [地址译码补丁](../psram/patches/rtl.patch) · [设备树窗口](../psram/ram.dts) · [装载器长度限制](../psram/boot.py)

## 挂载成功后谁打印了日志

内核参数 `root=mtd:rootfs rootfstype=romfs ro init=/init` 要求 Linux 把这个分区作为只读根目录，然后执行镜像里的 `/init`。它用 BusyBox 挂载 `/proc`、`/sys` 和 `/tmp`，打印内核版本与 `BusyBox ROMFS ready`，再把控制台交给 shell。为缩短串口输出，`quiet_romfs.py` 将登录图案脚本的内容换成等长注释，ROMFS 中文件的位置照旧。 [上游启动脚本](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/linux/rootfs/overlay/init) · [ROMFS 图案裁剪脚本](../psram/quiet_romfs.py)

如果看到 `Could not mount /data`，这一项来自 `/init` 尝试挂载另一个可写分区 `mtd:data`。PSRAM 版只声明了 `rootfs`，所以该尝试报错后脚本会继续。可以看后续有无 `BusyBox ROMFS ready` 和 `#` 判断它走到了哪里。 [实板日志末尾](jtag-boot-console.md#实板输出摘录) · [提示符判据](jtag-boot-console.md)
