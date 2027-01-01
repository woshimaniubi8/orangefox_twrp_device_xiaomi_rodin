# rodin OrangeFox 固件与硬件兼容性说明

## 1. 当前发布范围

当前镜像只在以下组合上完成实机验证：

| 项目 | 已验证值 |
| --- | --- |
| 设备 | Redmi Turbo 4 / `rodin` / `24129RT7CC` |
| vendor 固件 | `OS4.0.5.0.XOJCNXM`（同时 ABI 兼容 `OS4.0.4.0.XOJCNXM`） |
| kernel ABI | `6.6.118-android15-8`（boot 内核 `gf72a02f47f4b`，模块 vermagic `g54a15cf3acba`，逐符号 CRC 与 `__ksymtab` 对拍全部匹配） |
| 触摸控制器 | Goodix / FocalTech（沿用已验证的 SCP 禁用 + THP raw-frame 方案；HyperOS 4 首次刷入仍需实机回归） |
| vendor_boot | 303 固件 header v4、DTB、type-1 platform fragment |

不要把该镜像标记为“全版本通用”。建议发布文件名包含：

```text
OrangeFox-R12.0-Unofficial-rodin-system-compatible.img
```

从新源码首次重放 patch 后、尚未完成回归测试的构建应标记为测试版，例如：

```text
OrangeFox-R12.0-Unofficial-rodin-system-compatible.img
```

界面中显示的“3.0.303”不足以确认兼容性，必须比较完整 vendor fingerprint、kernel ABI 和触摸控制器。

## 只替换 `vendor_boot` 的边界

本设备树的最终镜像不是把一个完整的 `vendor_boot.img` 原样刷回设备。构建脚本
会从匹配固件的 type-1 platform ramdisk、DTB 和模块中重建 vendor boot，再合入
编译出的 type-2 Recovery fragment；当前 CN/Global 输入分别是：

```text
prebuilt/vendor_ramdisk00
prebuilt/global/vendor_ramdisk00
prebuilt/dtb/mt6899-rodin.dtb
prebuilt/global/modules/*.ko
```

因此仅替换 `prebuilt/vendor_boot_stock.img` 不能自动适配大多数系统版本：该文件
主要用于输入校验和导入参考，repacker 实际不会从它推导新的 kernel ABI、
`vendor_dlkm` 模块、触摸 HAL 或 FBE 安全组件。当前预检还会拒绝未登记的
header、DTB、ramdisk 和 SHA-256，绕过预检只会把旧 platform 与新系统
混用，可能导致 first-stage 挂载失败、触摸/OTG 不工作、Recovery 重启或 FBE
无法解密。

要支持一个新的 OTA/地区，至少需要从同一版本重新提取 `boot`、`init_boot`、
`vendor_boot`、`vendor_dlkm`/`odm_dlkm` 及其模块元数据，并同步触摸
HAL/配置、KeyMint/Gatekeeper/Weaver/secure-element、VINTF 和 TA。只有在
DTB、first-stage fstab、kernel vermagic/符号 CRC、模块依赖和安全 HAL 全部证明
二进制兼容时，才可以复用已有 Recovery fragment；这属于同一 profile 的小版本
复用，不是一个通用 `vendor_boot` 覆盖方案。

## 2. disable-avb 变体

每个固件基线会同时生成标准镜像和 `disable-avb` 镜像。例如 CN 基线为：

```text
OrangeFox-R12.0-Unofficial-rodin-system-compatible.img
OrangeFox-R12.0-Unofficial-rodin-disable-avb-system-compatible.img
```

后者保留相同的 DTB、type-2 recovery fragment、64 MiB 分区大小和重新计算的 vendor_boot AVB hash footer。它会修改 type-1 platform fragment 中供正常 Android 启动使用的 first-stage `fstab.*`：删除 fs_mgr flags 字段中的 `avb`、`avb=*` 和 `avb_keys=*`，保留所有分区路径、`slotselect`、`logical`、`first_stage_mount` 及其他挂载参数。它还向 vendor bootconfig 添加以下覆盖项：

```text
androidboot.vbmeta.device_state := "unlocked"
androidboot.verifiedbootstate := "orange"
androidboot.flash.locked := "0"
```

该变体用于 LK 已允许 fastboot 刷写、但 Android 仍收到 locked boot 属性，或需跳过 Android first-stage `fs_mgr` 对逻辑分区的 AVB 挂载校验的设备。它不会解锁 Bootloader，也不会改变 Boot ROM 或 LK 的验签与回滚策略；vendor_boot 自身仍保留有效的 AVB hash footer。应先保留标准镜像，并仅在确认需要上述绕过时刷入对应固件基线的 `disable-avb` 镜像。

## 3. 为什么不能混用其他版本的 vendor_boot

CN 最终 IMG 内置了 OS4.0.5（HyperOS 4）固件的以下内容：

- stock DTB 和 vendor_boot header/cmdline。
- 精简后的 OS4.0.5 type-1 platform ramdisk。
- 247 个与 OS4.0.5 平台匹配的 stock 模块。
- OS4.0.5（6.6.118）的触摸模块、SCP 模块和配套 TouchReport 用户态 HAL。
- OS4.0.5 vendor 基线的 KeyMint（含同步更新后的 KeyMint TA）、Gatekeeper、Weaver、secure-element。

新固件可能同时更新 kernel、DTB、vendor ramdisk、vendor_dlkm、SELinux、HAL 或 TA。混用后可能在 ADB 出现前重启、回落到官方 Recovery，或者正常系统无法启动。

要支持 `3.0.4.0`，应从该版本重新提取一整套输入并生成独立镜像，不能只替换版本字符串或单个 `vendor_boot`。

## 4. 同为 303 但没有触摸

已从 303 `vendor_dlkm` 确认 rodin 同时提供两套触摸驱动：

```text
goodix_core_rodin.ko
focaltech_touch_rodin.ko
```

Goodix 和使用等价手工修复的 FocalTech 路径均已有实机触控结果。设备树包含 `focaltech_touch_rodin.ko`、`libtouchreport_alg_fts.so` 和 FTS 配置；自动应用脚本会在编译前验证这些文件及全部加载入口。新源码重放已经通过干净 worktree 测试，但其第一次最终构建仍应在 FocalTech 设备上做一次启动、触摸和系统重启回归。

FocalTech 模块同样调用 SCP reserved-memory 和 IPI 接口，不能原样装入 Recovery。当前补丁将其 6 个 SCP helper 替换为 recovery-only `return 0`，保持 AP SPI、IRQ 和 THP 路径；CN 6.6.118 patched 模块 SHA-256 为 `6477387fb7474ce706c039bd6baf02969c62672eb200ac4dcc47a5a690f7f7cf`。

stock 系统会同时加载 Goodix 和 FocalTech 两个模块，因此 `/proc/modules` 只能证明驱动可用，不能证明实际绑定了哪一个。应检查 SPI driver symlink、input 名称和 probe 日志：

```bash
adb shell su -c '
for dev in /sys/bus/spi/devices/*; do
  echo "--- $dev"
  cat "$dev/modalias" 2>/dev/null
  readlink -f "$dev/driver" 2>/dev/null
done
for name in /sys/class/input/input*/name; do
  printf "%s: " "$name"
  cat "$name" 2>/dev/null
done'

adb shell su -c \
  'dmesg | grep -iE "TP is|goodix|focaltech|fts_ts|touch-spi" | tail -300'
```

若 driver/input/probe 显示 FocalTech，应核对最终 IMG 来自通过 preflight 的完整设备树，并收集 Recovery 中的 module probe、input 和 TouchReport 日志。新源码产物完成触摸、FBE、系统重启验证前不要作为稳定版发布。

## 5. “自动进入官方 Recovery”的排查顺序

1. 确认对方 Bootloader 确实已解锁，而不只是能进入 fastboot。
2. 核对对方收到的 IMG SHA-256，排除传输或重命名错误。
3. 记录 `fastboot getvar current-slot`，只刷当前槽位。
4. 刷完立即 `fastboot reboot recovery`，不要先进入系统，避免系统恢复 stock 镜像干扰判断。
5. 记录设备是直接进入官方 Recovery、先重启一次后进入，还是先进入系统后才恢复官方 Recovery。
6. 若 OrangeFox 从未出现 ADB，收集 pstore；无法取得 pstore时，需要该固件的 stock 分区输入做离线对比。

不要让测试者同时刷两个槽位，也不要让其刷 `vendor_ramdisk_recovery.cpio` 或 recovery-only 中间镜像。

## 6. 收集兼容性报告

设备处于 OrangeFox/TWRP 且有 ADB 时，在主机源码根目录执行：

```bash
device/xiaomi/rodin/tools/collect-compat-report.sh
```

也可以把待核对的 IMG 作为第二个参数：

```bash
device/xiaomi/rodin/tools/collect-compat-report.sh \
  rodin-report \
  out/target/product/rodin/OrangeFox-R12.0-Unofficial-rodin-system-compatible.img
```

脚本只执行读取操作，不解密 `/data`、不修改分区、不刷机。报告可能包含序列号、fingerprint 和日志，公开上传前应检查隐私信息。

## 7. 为新固件制作版本

至少收集以下同一槽位、同一 OTA 版本的输入：

- `boot`、`init_boot`、`vendor_boot`；`dtbo` 不作为 Recovery 构建输入固定。
- `vendor_dlkm`、`odm_dlkm` 和相关模块元数据。
- vendor/odm 中的触摸 HAL、配置和固件。
- KeyMint、Gatekeeper、Weaver、secure-element、MiTEE TA 和依赖库。
- 完整 `ro.vendor.build.fingerprint`、kernel version 和测试设备触摸供应商。

每个固件基线应生成独立 blob 清单、独立最终 IMG 和独立测试记录。只有两个版本的 DTB、platform fragment、kernel ABI、模块及安全 HAL 全部确认兼容后，才可以考虑合并发布。
