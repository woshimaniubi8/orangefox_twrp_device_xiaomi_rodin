# Prebuilt firmware artifacts

These files were extracted from official CN firmware packages. The default `cn`
profile currently uses CN `OS4.0.5.0.XOJCNXM` (HyperOS 4, kernel
`6.6.118-android15-8-gf72a02f47f4b-abogki551678766-4k`; the same kernel payload
and platform ABI are shared with `OS4.0.4.0.XOJCNXM`). Update all of them
together when changing the firmware base.

All files under `prebuilt/` are stored as ordinary Git blobs. Git LFS is not
required for checkout or CI, and a pointer file must never be committed in
place of a firmware artifact.

| File | Source | SHA-256 |
| --- | --- | --- |
| `kernel` | LZ4 kernel payload from CN OS4.0.5 `boot.img` (also identical to OS4.0.4 `boot.img`) | `e3442286c62d29d72a0aff08a480d4f86bd03aec439bd702d2dfaa3fed1d681d` |
| `dtb/mt6899-rodin.dtb` | DTB from CN OS4.0.5 `vendor_boot.img` (byte-identical to OS3.0.303 and OS4.0.4) | `38369239c984fc191e36d043d19ccbea4c1cd09ee6c80f8646d9493f650a30ae` |
| `global/vendor_ramdisk00` | locally extracted type-1 platform fragment from Global OS3.0.301.0.WOJMIXM `vendor_boot.img` | `349cc6598f70ae401afe3071abed6de00815af39c5aded3551cff23364208731` |
| `global/modules/*.ko` | matching Global OS3.0.301.0.WOJMIXM `vendor_dlkm` modules | per-file checks in `verify-build-inputs.sh` |
| `vendor_boot_stock.img` | direct copy of CN OS4.0.5 `vendor_boot.img` (64 MiB) | `206e4f72208af36f37f8f456b5083537cbed7057d574fee22f33bb9fc2ab28a7` |
| `vendor_ramdisk00` | type-1 platform fragment from CN OS4.0.5 `vendor_boot.img` (247 stock modules) | `5f0690670e56b41c8452081bf81b8d7ff695bfa28c7321921acfb84544c5c4fd` |

Do not mix these files with artifacts from another firmware release. The
system-compatible post-build step uses `vendor_ramdisk00` as an immutable
source. It removes only the stock-recovery programs, services, graphics, and
misplaced recovery HAL VINTF fragments that the type-2 OrangeFox fragment
replaces. The generated type-1 fragment retains the byte-identical stock
first-stage runtime, SELinux data, fstab, firmware, and all 247 CN (or 244 Global)
stock modules required by normal Android boot. Both generated fragments use LZ4. The supplied
kernel advertises zstd support, but a real-device zstd test failed before ADB
became available.

The retained type-1 platform fragment also supplies the stock
`android.hardware.boot-service.mtk_recovery` AIDL BootControl binary and its
VINTF fragment. OrangeFox replaces only its stock init rc with a recovery rc
that preloads `librodin_libcxx_compat.so`; this keeps `bootctl` on the stock
AIDL path instead of falling back to the legacy HIDL UFS boot-region code.

The default build profile is `cn` (CN OS4.0.5.0.XOJCNXM, 6.6.118), which uses
`vendor_ramdisk00`. Its stock AVB vendor fingerprint is
`alps/hal_mgvi_64_64only_armv82/mgvi_64_64only_armv82:15/AP3A.240905.015.A2/OS4.0.5.0.XOJCN:user/release-keys`.
Global
OS3.0.301.0.WOJMIXM must instead use `global/vendor_ramdisk00`; select it with
`RODIN_FIRMWARE_VARIANT=global`. The Global profile changes the retained type-1
platform fragment and replaces the seven Recovery-only touch, haptic, and eSE
modules from `global/modules/` before the recovery fragment is packed. Its DTB,
fstab, init, SELinux data, and stock recovery fragment were verified identical
to the CN base, so the remaining OrangeFox recovery resources stay shared.

The textual device-tree patch deliberately does not embed the 29 MiB Global
fragment. Populate it from the matching full firmware package before using the
Global profile:

```bash
device/xiaomi/rodin/tools/import-global-firmware-inputs.sh \
  /path/to/rodin_global_images_OS3.0.301.0.WOJMIXM_16.0/images/vendor_boot.img
```

The importer accepts only the verified 64 MiB Global `vendor_boot.img` and
checks its hash, extracted type-1 fragment, and DTB before atomically replacing
`global/vendor_ramdisk00`.
