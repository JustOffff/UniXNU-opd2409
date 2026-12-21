# sysinfo

本机 OPD2409 的硬件证据。二进制文件不入库，只保留文本记录，便于复核与重现。

## 已跟踪

| 文件 | 内容 |
| --- | --- |
| `uefi-elf.txt` | 原厂 `uefi_a` 的 ELF 头解析结果：FD base `0xA7000000`、size `0x2A8000` |

## 未跟踪（可重现）

| 文件 | 大小 | 来源 |
| --- | --- | --- |
| `uefi.img` | 2.67 MB | OTA 包 `payload.bin` 的 `uefi` 分区 |
| `dtbo.img` | 24 MB | OTA 包 `payload.bin` 的 `dtbo` 分区 |
| `live.dtb` | 1.12 MB | `dtbo.img` 的第 6 个条目（`ro.boot.dtb_idx=6`） |

## 重现步骤

```sh
# 1. 取官方全量包（版本需与本机一致：OPD2409_16.0.10.600(CN01)）
#    daxiaamu / onfix 均可，下载后用 payload_dumper 处理

# 2. 解开 payload
python tools/payload_dumper/payload_dumper.py --out out/ --images dtbo,uefi payload.bin

# 3. 取本机启动的那份 DTB（dtb_idx = 6）
#    dtbo.img 是 Android DTBO 格式：
#      magic 0xd7b7ab1e, 32 字节头, 16 字节条目表
#      条目 6 的 (size, offset) 即目标 DTB
```

## 关键结论

- `dtbo.img` 的 **16 个条目全部是 erhai 平台的 DTB**（`model = "Qualcomm Technologies, Inc. Sun MTP,erhai…"`），`qcom,board-id` 均为 `0x0004000800000000`。
- 本机启动的条目 6 是 `Sun MTP,erhai_export`，其 `splash_region = 0xfc800000 + 0x2b00000`，与 erhai 真机实测值一致。
- **DTB 里的 `dtbo` 是 overlay**（根节点下只有 `fragment@N`），完整的 `/memory` 与 `/reserved-memory` 在 `vendor_boot.img` 内的 13 份基准 DTB 中。
- 原厂 `uefi_a` 的 ELF `PT_LOAD` 表明 FD base/size 为 `0xA7000000` / `0x2A8000`，与 erhai 完全相同。
