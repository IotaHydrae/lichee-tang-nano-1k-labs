# KianV Linux on Tang Nano 1K / 在 Tang Nano 1K 上启动 Linux

This port of KianV Ångström boots Linux 7.4.0 and BusyBox on the Tang Nano 1K with an 8 MiB LY68L6400-series PSRAM chip soldered to U6. The USB-C connection loads the images and carries the read-only boot log. [Upstream KianV Ångström](https://github.com/splinedrive/kianv-angstrom/tree/39027f98429847d74cf2d6389a47d55ec0ec552c)

这个 KianV Ångström 移植在加焊了 8 MiB LY68L6400 系列 PSRAM 的 Tang Nano 1K 上启动 Linux 7.4.0 和 BusyBox。芯片焊在 U6，USB-C 用来上传镜像和读取启动日志。[实板启动记录](notes/jtag-boot-console.md#实板输出摘录)

## USB boot / USB 启动

Set up the FPGA tools from the [quick start](../../README.md). For the Linux build, add an RV32-capable GNU toolchain with RV32IA/ILP32 `libgcc.a`, `ld.lld`, `dtc`, `genromfs` and the Linux and Buildroot host dependencies. USB boot also needs OpenOCD with the FTDI driver. [Upstream build requirements](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/docs/build-and-runtime.md) · [Buildroot host tools](https://buildroot.org/downloads/manual/manual.html#requirement)

先按[快速开始](../../README.md)配置 FPGA 工具。构建 Linux 还需要支持 RV32 的 GNU 工具链（含 RV32IA/ILP32 的 `libgcc.a`）、`ld.lld`、`dtc`、`genromfs`，以及 Linux 和 Buildroot 的宿主机依赖。USB 启动还需要带 FTDI 驱动的 OpenOCD。[上游构建依赖](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/docs/build-and-runtime.md) · [Buildroot 宿主机工具](https://buildroot.org/downloads/manual/manual.html#requirement)

With the board connected, run from the repository root. The first build downloads the pinned sources. Use `CROSS=...` if your toolchain prefix differs from `riscv64-unknown-elf-`.

接板后在工程根目录运行。首次构建会下载固定版本的源码。交叉工具链前缀默认是 `riscv64-unknown-elf-`，需要时用 `CROSS=...` 指定。

```sh
make EXAMPLE=kianv_angstrom psram-boot
```

After building, the tested board took about 5 minutes to upload and another 12 minutes to reach the BusyBox `#` prompt. To follow the boot log from another terminal, run the command below. [Log and progress guide](notes/jtag-boot-console.md) · [OpenOCD troubleshooting](notes/openocd-libjim.md)

构建完成后，实板上传约 5 分钟，再等约 12 分钟可看到 BusyBox 的 `#`。可在另一个终端用下面的命令跟踪启动日志。[日志与进度](notes/jtag-boot-console.md) · [OpenOCD 排障](notes/openocd-libjim.md)

```sh
tail -n 30 -F build/kianv-angstrom/psram/boot.log
```

- [Engineering notes / 工程笔记](notes/README.md)
- [Smoke test and external NOR variant / 自检与外接 NOR 版](notes/external-nor-boot.md)
- [Upstream license / 上游许可证](LICENSE) · [Notice / 版权声明](NOTICE)
