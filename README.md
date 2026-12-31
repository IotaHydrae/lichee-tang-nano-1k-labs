# Tang Nano 1K Labs / Tang Nano 1K 实验

FPGA examples for the Sipeed Tang Nano 1K (`GW1NZ-LV1`).

适用于 Sipeed Tang Nano 1K（`GW1NZ-LV1`）的 FPGA 例程。

## Get started / 快速开始

```sh
git clone https://github.com/IotaHydrae/lichee-tang-nano-1k-labs.git
cd lichee-tang-nano-1k-labs
```

On Linux, unpack OSS CAD Suite so its tools are in `.tools/oss-cad-suite/bin/`, or set `OSS_CAD_SUITE` to its installation directory. Connect the board with a USB-C data cable. [OSS CAD Suite releases](https://github.com/YosysHQ/oss-cad-suite-build/releases)

在 Linux 上解压 OSS CAD Suite，让工具位于工程内的 `.tools/oss-cad-suite/bin/`，也可以用 `OSS_CAD_SUITE` 指定安装目录。用 USB-C 数据线连接开发板。[OSS CAD Suite 下载](https://github.com/YosysHQ/oss-cad-suite-build/releases)

```sh
make sim
make detect
make load
```

These commands simulate the blink example, detect the board and load the bitstream into FPGA SRAM. The red LED toggles every half second.

这三条命令依次仿真闪灯例程、检测开发板、将位流临时加载到 FPGA。红灯每半秒切换一次亮灭状态。

For USB permission errors, follow the udev setup. 如果 USB 设备权限不足，按指南配置 udev。[openFPGALoader USB setup / USB 权限配置](https://trabucayre.github.io/openFPGALoader/guide/install.html#udev-rules)

## More examples / 更多例程

- Test the PSRAM soldered to U6. 测试加焊在 U6 的 PSRAM。[PSRAM self-test / PSRAM 自检](examples/psram_test/README.md)
- Boot Linux 7.4.0 from an 8 MiB U6 PSRAM chip over USB. 通过 USB 把镜像写入 U6 的 8 MiB PSRAM，再启动 Linux 7.4.0。[KianV Linux / KianV Linux 启动](examples/kianv_angstrom/README.md)
