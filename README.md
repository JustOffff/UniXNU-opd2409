# UniXNU-opd2409

OPPO Pad 4 Pro（OPD2409 / OP615CL1 / SM8750P）的 UniXNU 设备仓库。

目标与 erhai 相同：把 XNU 送进入口，屏幕依次显示「绿色条 → S1..S6」。
目标镜像是**未修改的 iPad7,1 / iPadOS 17.7.11（21H461）**。

## 为什么从 erhai 派生

OPD2409 与 OnePlus Pad 2 Pro（erhai / OPD2413）是**同一块板子的两个品牌版**。
依据是本机 `dtbo.img` 里的 16 份 DTB：

| 证据 | 值 |
| --- | --- |
| 全部 16 份 DTB 的 `model` | `Qualcomm Technologies, Inc. Sun MTP,erhai…`（erhai / erhai-O / erhai-O_EU / erhai_GDPR / erhai_export / DVT 变体） |
| `qcom,board-id` | 全部 `0x0004000800000000` |
| `compatible` | 全部 `qcom,sun-mtp qcom,sun qcom,sunp-mtp qcom,sunp qcom,mtp` |
| 本机启动的 DTB | `ro.boot.dtb_idx = 6` → `Sun MTP,erhai_export` |
| DTB #6 的 `splash_region` | `0x0,0xfc800000 + 0x0,0x2b00000` |

`0xfc800000 + 0x2b00000` 与 erhai 在真机上测到的值**逐字节相同**，因此 erhai 的全部硬件常量可以直接沿用。

## 本机实测值

| 项 | 值 | 来源 |
| --- | --- | --- |
| 型号 / 代号 | `OPD2409` / `OP615CL1` | `ro.product.model` / `ro.product.device` |
| 平台 | `sun`，SoC `SM8750P` | `ro.board.platform` / `ro.soc.model` |
| 构建 | `OPPO/OPD2409/OP615CL1:16/AP3A.240617.008/V.32944c8…` | `ro.build.fingerprint` |
| 系统 | Android 16 / ColorOS V16.1.0 | `ro.build.version.release` |
| 内存 | 11717264 kB ≈ **12 GiB** | `/proc/meminfo` |
| 屏幕 | **2400 × 3392**，420 dpi | `wm size` / `wm density` |
| 面板 | `qcom,mdss_dsi_panel_XN242_P_D_A0024_vid` | DTB 字符串 |
| 触控 | `novatek,nf_nt36536` | DTB 字符串 |
| UFS | `1d84000.ufshc` | `ro.boot.boot_devices` |
| 槽位 | `_a`，A/B，`dtb_idx=6`，`dtbo_idx=0` | `ro.boot.*` |
| 引导 | `vbmeta.device_state=unlocked`，`flash.locked=0` | `ro.boot.*` |

### 分区（与 OPPO/OnePlus 一致）

| 分区 | 节点 | 大小 |
| --- | --- | --- |
| `uefi_a` | `sde1` | `0x500000` |
| `boot_a` | `sde12` | `0x6000000` |
| `init_boot_a` | `sde30` | `0x800000` |
| `vendor_boot_a` | `sde23` | `0x6000000` |
| `dtbo_a` | `sde16` | `0x1800000` |

**OPPO 同样有 `uefi_a`**，说明 erhai 的 UEFI 引导链结构可以复用。

### FD 基址（已在本机验证）

从本机原厂 `uefi_a`（`sysinfo/uefi.img`）提取的 ELF 头，完整输出见
`sysinfo/uefi-elf.txt`：

```
ELF64 LE, e_type=0x2, e_machine=0x28 (AArch64), e_entry = 0xA7000000
PT_LOAD [1]  off=0x1000  vaddr=paddr=0xA7000000
             filesz=memsz=0x2A8000  flags=RWX  align=0x1000
first _FVH (firmware volume) signature at file offset 0x1028
```

**FD base `0xA7000000`、size `0x2A8000`，与 erhai 记录的完全一致。此项风险已排除。**

## 沿用自 erhai、仍需在本机复测的值

| 项 | 值 | 风险 |
| --- | --- | --- |
| ~~FD base / size~~ | ~~`0xA7000000` / `0x2A8000`~~ | ✅ **已在本机验证，与 erhai 一致** |
| GICD | `0x16000000` + `0x10000` | SM8750 通用值，低风险 |
| GICR | `0x16080000` + `0x200000`，stride `0x40000` | 同上 |
| APSS_HM | `0x16000000` + `0x02000000` | 同上 |
| timebase | 19.2 MHz | CNTFRQ_EL0，低风险 |
| **owned window** | **`0x10000000`（256 MiB）** | **高风险**：取自 erhai 的 firmware memory map，本机 12 GiB SKU 的保留区可能不同 |
| CPU MPIDR | `0`（单核 bring-up） | 单核不受影响，开 SMP 前必须复测 |

`owned_memory_size` 是最需要先验证的一项：erhai 踩过 `EFI_OUT_OF_RESOURCES` 的坑，请求必须**恰好等于** firmware 的「Kernel」保留区。

## 目录

```
board.toml                       板级描述
configs/opd2409_defconfig        源码内核配置（无 UFS/AES/GPU）
patches/unixnu-source-kernel.patch   上游适配补丁（含 embed_payload）
scripts/make-opd2409-adt.py      Apple 设备树生成器（cpu0 + GICv3）
scripts/test-adt.py              ADT 契约测试
scripts/test-upstream.py         入口脚本 + 板级配置测试
scripts/check-board.py           板级配置校验
scripts/check-memory-map.py      UEFI 内存表 vs 真机 DT 交叉校验
drivers/BootProgress/            S1..S6 屏幕检查点 + panic 页
.github/workflows/xnu.yml        macOS Actions 内核构建
upstream.rev                     锁定的上游提交
unixnu                           入口脚本（准备补丁树后转发）
```

## 关键：`embed_payload`

```toml
[bootimg]
embed_payload = true
```

erhai 实测：一加 ABL 在 `fastboot boot` 时会用 `init_boot` 的 ramdisk **替换**传入的 ramdisk 字段，导致 payload 被换走。

**这个仓库沿用该设置，但 OPPO 的 ABL 是否同样行为尚未验证。** 如果第一次 `fastboot boot` 找不到 `unixnu.toml`，就说明 OPPO 不覆盖 ramdisk，此时可以关掉这一项。

## 构建

```sh
python unixnu --prepare
python unixnu defconfig opd2409_defconfig
python unixnu bootimg --dtb <本机 DTB> --ramdisk <payload.img> -o boot.img
```

内核和 payload 在 GitHub Actions 中构建：

```
Actions → opd2409 XNU (OPPO Pad 4 Pro) → Run workflow
```

## 真机测试

```bat
adb reboot bootloader
fastboot boot boot.img
```

**只用 `fastboot boot`，不要 `flash`。**

预期屏幕顺序：

```
绿色条                UEFI 已退出，DarwinEnter 跳板执行
S1: XNU entry, MMU off
S2: bootstrap maps ready
S3: MMU enabled
S4: arm_init entered
S5: PE_init_platform ready
S6: kernel VM and exception vectors ready
```

判定：

| 现象 | 含义 |
| --- | --- |
| USB 消失、不回 Android | 代码在 EL1 跑（正常） |
| 约 26 秒回 Android | 固件崩了被 fallback |
| 看门狗约 11 分钟后复位 | 死循环兜底 |
| 屏幕停在某个 S 标记 | 卡在那一步 |

## 硬复位

**电源键 + 音量上 长按 15 秒**。

## 已知风险

1. **OPPO ABL 行为未知**：`embed_payload` 是否必须，需首次测试确认。
2. **内存窗口**：`owned_memory_size = 0x10000000` 来自 erhai，12 GiB SKU 需复测。
3. ~~**FD 基址**~~：已从本机 `uefi_a` 的 ELF PT_LOAD 验证为 `0xA7000000 / 0x2A8000`，与 erhai 一致。
4. **面板驱动**：DTB 里同时存在 `XN242`、`nt36532`、`nt37801`、`vtdr6130` 等驱动节点，实际点亮的是哪一个需在真机上确认。

## 上游同步

`upstream.rev` 固定构建所用的上游提交。升级时先改这个文件、检查补丁与测试，确认兼容再提交。
