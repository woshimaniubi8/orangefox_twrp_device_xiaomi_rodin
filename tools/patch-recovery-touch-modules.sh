#!/bin/bash

set -euo pipefail

MODULE_DIR="${1:-$(dirname "$0")/../recovery/root/lib/modules}"
FIRMWARE_VARIANT="${RODIN_FIRMWARE_VARIANT:-cn}"
SCP="$MODULE_DIR/scp.ko"
GOODIX="$MODULE_DIR/goodix_core_rodin.ko"
FOCALTECH="$MODULE_DIR/focaltech_touch_rodin.ko"
RETURN_ZERO_HEX="00008052c0035fd6"
ENABLE_THP_HEX="09dd06b9"

# CN HyperOS 4 OS4.0.5.0.XOJCNXM (kernel 6.6.118) stock and recovery-patched module hashes.
# These replace the retired CN OS3.0.303 (6.6.77) default hashes; Global keeps its own set below.
SCP_STOCK_SHA256="30594f58314f24c9005b1d903446b0130b119558eca8998901982d1af8e1fdb7"
GOODIX_STOCK_SHA256="135c44629e41f7098a3163b4e9a3e0212083dd2a6f6e3cfdf6601c09b8be2e7a"
FOCALTECH_STOCK_SHA256="e040c936aa88190ed1f2f7e28f1ea8a95fa6596744ff63dbe28043b2a372cee4"
SCP_PATCHED_SHA256="1e3be1d0c63d5aff624c1e65899b632d8547b48c3b547e32ff9b653bd520b01a"
GOODIX_PATCHED_SHA256="9d03372316568662dbb7bb48ee1d7507bfdc24401abe4b38ee46dc06ac50345d"
# CN 6.6.118 stock goodix_core_rodin.ko already enables default_thp (09dd06b9 at 0x12e08),
# so there is no separate NO_THP stock variant for the current CN baseline.
GOODIX_NO_THP_SHA256=""
FOCALTECH_PATCHED_SHA256="6477387fb7474ce706c039bd6baf02969c62672eb200ac4dcc47a5a690f7f7cf"
GLOBAL_SCP_STOCK_SHA256="98665c1d07accbb98c6d804ab39c20c9831a9c04a87e876b9f6b166382bbe486"
GLOBAL_GOODIX_STOCK_SHA256="7b37fdd569944ce3618002e734fb01a32183b3cf105ea0046494755104192a94"
GLOBAL_FOCALTECH_STOCK_SHA256="2a744c0ba60ae41c7acd6d3339685321edb7ad6eb4ff690c5c1e6d4b233e86fa"
GLOBAL_SCP_PATCHED_SHA256="c2f2ecaed08f034dd1746a306dbe502e432a3354e89c26485337fcb46636aa93"
GLOBAL_GOODIX_PATCHED_SHA256="d12a4ecaab40edea9c4cff660110200772275e467f556ba349cc192cb9df43ce"
GLOBAL_FOCALTECH_PATCHED_SHA256="dbe329759a1a83504bc5066b8f320331d9e8070545dc2b3b521a9acdc8b31b37"

read_hex() {
    od -An -v -tx1 -j "$2" -N 8 "$1" | tr -d ' \n'
}

patch_return_zero() {
    local file="$1"
    local offset="$2"
    local label="$3"
    local current

    current="$(read_hex "$file" "$offset")"
    if [[ "$current" == "$RETURN_ZERO_HEX" ]]; then
        printf '%s is already patched\n' "$label"
        return
    fi

    # Every target function starts with PACIASP. Refuse unknown binaries or
    # offsets instead of writing into an unverified module.
    if [[ "${current:0:8}" != "3f2303d5" ]]; then
        printf 'unexpected bytes for %s at 0x%x: %s\n' "$label" "$offset" "$current" >&2
        exit 1
    fi

    # This script is also invoked by BOARD_RECOVERY_IMAGE_PREPARE, where
    # Android's PATH interposer rejects perl. python3 is a controlled Android
    # build tool and writes only the checked eight-byte instruction sequence.
    python3 - "$file" "$offset" "$RETURN_ZERO_HEX" <<'PY'
import sys

path, offset_text, patch_hex = sys.argv[1:]
offset = int(offset_text, 0)
patch = bytes.fromhex(patch_hex)
if len(patch) != 8:
    raise SystemExit("unexpected recovery module patch size")
with open(path, "r+b") as module:
    module.seek(offset)
    module.write(patch)
PY
    [[ "$(read_hex "$file" "$offset")" == "$RETURN_ZERO_HEX" ]]
    printf 'patched %s at 0x%x\n' "$label" "$offset"
}

restore_default_thp() {
    local file="$1"
    local offset=$((0x12e08))
    local current

    current="$(od -An -v -tx1 -j "$offset" -N 4 "$file" | tr -d ' \n')"
    if [[ "$current" == "$ENABLE_THP_HEX" ]]; then
        echo "goodix:default_thp already enables the raw-frame path"
        return
    fi
    if [[ "$current" != "1fdd06b9" ]]; then
        printf 'unexpected bytes for goodix:default_thp at 0x%x: %s\n' \
            "$offset" "$current" >&2
        exit 1
    fi

    python3 - "$file" "$offset" "$ENABLE_THP_HEX" <<'PY'
import sys

path, offset_text, patch_hex = sys.argv[1:]
offset = int(offset_text, 0)
patch = bytes.fromhex(patch_hex)
if len(patch) != 4:
    raise SystemExit("unexpected Goodix THP patch size")
with open(path, "r+b") as module:
    module.seek(offset)
    module.write(patch)
PY
    [[ "$(od -An -v -tx1 -j "$offset" -N 4 "$file" | tr -d ' \n')" == "$ENABLE_THP_HEX" ]]
    echo "restored goodix:default_thp raw-frame path at 0x12e08"
}

case "$FIRMWARE_VARIANT" in
    cn) ;;
    global)
        SCP_STOCK_SHA256="$GLOBAL_SCP_STOCK_SHA256"
        GOODIX_STOCK_SHA256="$GLOBAL_GOODIX_STOCK_SHA256"
        FOCALTECH_STOCK_SHA256="$GLOBAL_FOCALTECH_STOCK_SHA256"
        SCP_PATCHED_SHA256="$GLOBAL_SCP_PATCHED_SHA256"
        GOODIX_PATCHED_SHA256="$GLOBAL_GOODIX_PATCHED_SHA256"
        FOCALTECH_PATCHED_SHA256="$GLOBAL_FOCALTECH_PATCHED_SHA256"
        ;;
    *)
        echo "unsupported RODIN_FIRMWARE_VARIANT: $FIRMWARE_VARIANT" >&2
        exit 1
        ;;
esac

[[ -f "$SCP" && -f "$GOODIX" && -f "$FOCALTECH" ]] || {
    echo "Android 16 SCP/Goodix/FocalTech modules are missing from $MODULE_DIR" >&2
    exit 1
}

scp_sha="$(sha256sum "$SCP" | cut -d' ' -f1)"
goodix_sha="$(sha256sum "$GOODIX" | cut -d' ' -f1)"
focaltech_sha="$(sha256sum "$FOCALTECH" | cut -d' ' -f1)"

if [[ "$scp_sha" != "$SCP_STOCK_SHA256" &&
      ( -z "$SCP_PATCHED_SHA256" || "$scp_sha" != "$SCP_PATCHED_SHA256" ) ]]; then
    echo "refusing unrecognized scp.ko: $scp_sha" >&2
    exit 1
fi
if [[ "$focaltech_sha" != "$FOCALTECH_STOCK_SHA256" && \
      ( -z "$FOCALTECH_PATCHED_SHA256" || "$focaltech_sha" != "$FOCALTECH_PATCHED_SHA256" ) ]]; then
    echo "refusing unrecognized focaltech_touch_rodin.ko: $focaltech_sha" >&2
    exit 1
fi
if [[ "$goodix_sha" != "$GOODIX_STOCK_SHA256" && \
      ( -z "$GOODIX_PATCHED_SHA256" || "$goodix_sha" != "$GOODIX_PATCHED_SHA256" ) && \
      "$goodix_sha" != "$GOODIX_NO_THP_SHA256" ]]; then
    echo "refusing unrecognized goodix_core_rodin.ko: $goodix_sha" >&2
    exit 1
fi

# Recovery mode does not reserve or load the main SCP firmware. Keep the
# original module ABI and symbol CRCs, but do not register the SCP platform
# driver. Goodix still probes its AP-side SPI path; its SCP offload helpers are
# disabled because their backing memory and IPI endpoint do not exist here.
# Both CN OS4.0.5 and Global OS4.0.2 (both kernel 6.6.118) place scp:init_module
# at file offset 0x20c04. All Goodix/FocalTech SCP helper offsets are identical
# across both builds and verified against the pinned hashes above.
patch_return_zero "$SCP" $((0x20c04)) "scp:init_module"
patch_return_zero "$GOODIX" $((0x26e90)) "goodix:scp_tp_get_reserve_mem"
patch_return_zero "$GOODIX" $((0x26f64)) "goodix:scp_tp_ipi_send"
patch_return_zero "$GOODIX" $((0x27014)) "goodix:scp_tp_sendparam"
patch_return_zero "$GOODIX" $((0x271c0)) "goodix:scp_tp_init"
patch_return_zero "$GOODIX" $((0x27678)) "goodix:scp_tp_exit"
patch_return_zero "$GOODIX" $((0x276cc)) "goodix:scp_tp_switch"
patch_return_zero "$FOCALTECH" $((0x35b64)) "focaltech:scp_tp_get_reserve_mem"
patch_return_zero "$FOCALTECH" $((0x35c38)) "focaltech:scp_tp_ipi_send"
patch_return_zero "$FOCALTECH" $((0x35ce8)) "focaltech:scp_tp_sendparam"
patch_return_zero "$FOCALTECH" $((0x35e94)) "focaltech:scp_tp_init"
patch_return_zero "$FOCALTECH" $((0x3634c)) "focaltech:scp_tp_exit"
patch_return_zero "$FOCALTECH" $((0x363a0)) "focaltech:scp_tp_switch"

# Xiaomi's TouchReport daemon consumes Goodix raw frames and writes
# the resulting coordinates back through /dev/xiaomi-touch. Keep THP enabled;
# the earlier standard-event experiment is not compatible with this pipeline.
restore_default_thp "$GOODIX"

[[ "$(sha256sum "$SCP" | cut -d' ' -f1)" == "$SCP_PATCHED_SHA256" ]]
[[ "$(sha256sum "$GOODIX" | cut -d' ' -f1)" == "$GOODIX_PATCHED_SHA256" ]]
[[ "$(sha256sum "$FOCALTECH" | cut -d' ' -f1)" == "$FOCALTECH_PATCHED_SHA256" ]]

echo "Recovery-only SCP/Goodix/FocalTech patch complete"
