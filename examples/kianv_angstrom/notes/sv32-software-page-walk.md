# 小型 KianV 怎样给 Linux 做 Sv32 地址翻译

**硬件记住常用翻译，固件负责查没记住的页。** Linux 和程序使用虚拟地址，PSRAM 接收实际的物理地址。KianV 用 TLB 保存最近的翻译，命中时硬件直接给出物理地址，缺项时机器模式固件读 Linux 的页表再回填。当前实板能从启用分页的内核跑到 BusyBox。 [实板启动日志](jtag-boot-console.md#实板输出摘录)

若串口停在开启分页附近，先取出这几条记录，检查是否继续执行到 `0xc000…` 的内核虚拟地址。再到 `handle_trap()` 和 `sv32_walk()` 查对应代码。 [陷入处理](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_trap.c)

```sh
rg -a 'T00000010|E0000000c|T00000002 c000' build/kianv-angstrom/psram/boot.log
```

## 一次 TLB 缺项怎么补上

1. CPU 用虚拟页号查 TLB。硬件给取指和数据访问各留 128 个表项。匹配时还要满足取指、读或写的权限。 [上游 Sv32 TLB](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/rtl/mmu/sv32_tlb.sv)
2. 硬件查不到合适的项，就带着访问类型和虚拟地址陷入机器模式。`sv32_walk()` 从 `satp` 找根页表，按 Sv32 的索引读取第一级，必要时再读第二级。它检查页表项的有效位和访问权限，并维护访问位 A、写入时的脏位 D。 [软件查表函数](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_sv32.c)
3. 若找到能访问的物理页，`handle_trap()` 写入硬件的 TLB 回填寄存器，回到原指令重试。失败时把相应的页错误或访问错误交给 Linux。常见的 S 模式控制寄存器与 `sfence.vma` 也由固件处理，后者会让旧的 TLB 项失效。 [陷入处理](https://github.com/splinedrive/kianv-angstrom/blob/39027f98429847d74cf2d6389a47d55ec0ec552c/firmware/kianv_angstrom_trap.c)

## 移植到 U6 时改了什么

原 iCEstick 布局在 PSRAM 头部保留启动区，普通上下文 RAM 的下限是 `0x80100000`。这里把内核放到了 `0x80000000`，因此把 `SV32_RAM_BASE` 改到 PSRAM 起始地址。遍历时对实际要读的 `table_pa` 做范围检查，先排除超出 32 位物理地址的页号，再确认页表页在本板 8 MiB RAM 内。ROMFS 的映射窗口另作只读检查。 [本例程 SBI 补丁](../psram/patches/sbi.patch) · [ROMFS 的只读地址](romfs-in-psram.md)

成功启动时，`T00000010` 表示取指 TLB 缺项，紧接着的 `E0000000c` 表示取指页错误。此时 `satp` 为 `0x80080338`，根页表在 `0x80338000`。后面还能看到 `0xc00000a0` 的陷入记录和内核启动信息。看到这条页错误时，应结合程序计数器和后续日志判断 CPU 走到了哪里。

```text
T00000010 80000098 80000098 c0000098 80080338
E0000000c 80000098 80000098 c0000098 80080338
T00000002 c00000a0 10551073 c0000098 80080338
```

一次 TLB 缺项会带来固件执行、额外的 PSRAM 读写和指令重试。这样用运行时间换掉硬件查表电路。启动到 `#` 覆盖了这次内核和 BusyBox 的分页路径，TLB 命中率和重负载的软件查表开销尚无实板测量。 [FPGA 资源笔记](fit-kianv-on-gw1nz-1.md)
