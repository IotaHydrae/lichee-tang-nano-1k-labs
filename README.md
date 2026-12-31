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
