# 启动命令报 libjim.so.0.82 缺失怎么定位

**这条错误出现在电脑启动 OpenOCD 时。** 本机在 `PATH` 中先找到 `/usr/local/bin/openocd`，它依赖的 `libjim.so.0.82` 缺失。启动脚本还没开始写 PSRAM 就退出。已修复的 `make EXAMPLE=kianv_angstrom psram-boot` 会优先选工程里准备的 OpenOCD，并为启动步骤指定它的库目录。 [工具选择规则](../psram/Makefile)

可以用下面两条命令检查当前终端看到的系统 OpenOCD。

```sh
command -v openocd
openocd --version
```

## 复现时的报错

```text
openocd: error while loading shared libraries: libjim.so.0.82: cannot open shared object file: No such file or directory
```

`boot.py` 先执行 OpenOCD 的版本检查，退出码 `127` 对应这次可执行文件加载失败。在修复前，同一块板用 `make EXAMPLE=kianv_angstrom detect` 能读到 FPGA 的 IDCODE `0x0100681b`。这个检测走 openFPGALoader，说明 USB JTAG 和 FPGA 已经能连通。 [脚本检查顺序](../psram/boot.py) · [板卡检测规则](../Makefile)

## 核对修复后的选择

在已构建的工程根目录查看启动规则会给脚本传入哪个 OpenOCD 路径。

```sh
make -n EXAMPLE=kianv_angstrom psram-boot | rg '^python3 psram/boot.py'
```

在本机，`--openocd` 后面的路径应以 `build/kianv/tools/openocd/usr/bin/openocd` 结尾。Makefile 只在启动规则里为这份 OpenOCD 设置配套库路径。没有工程内的工具时会去 `PATH` 查找，也可以用 `OPENOCD=/path/to/openocd` 指定自己的版本。做实际启动前可用 `make EXAMPLE=kianv_angstrom detect` 确认 JTAG 能识别板子。 [OpenOCD 选择规则](../psram/Makefile)

2026-12-30 修复后，用默认命令启动时确认加载 OpenOCD 0.12.0，完成了 558 块数据的写入和回读，最终看到 BusyBox 的 `#`。 [实板输出摘录](jtag-boot-console.md#实板输出摘录) · [写入与回读判据](jtag-psram-upload.md)
