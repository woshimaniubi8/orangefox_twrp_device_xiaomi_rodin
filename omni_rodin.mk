$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)
$(call inherit-product, vendor/twrp/config/common.mk)
$(call inherit-product, device/xiaomi/rodin/device.mk)

PRODUCT_DEVICE := rodin
PRODUCT_NAME := omni_rodin
PRODUCT_BRAND := Redmi
PRODUCT_MODEL := 24129RT7CC
PRODUCT_MANUFACTURER := Xiaomi
PRODUCT_RELEASE_NAME := Redmi Turbo 4

PRODUCT_GMS_CLIENTID_BASE := android-xiaomi

# Keep build fingerprint consistent with the CN HyperOS 4 vendor baseline
# (OS4.0.5.0.XOJCNXM, vendor API 35 on kernel 6.6.118).
BUILD_FINGERPRINT := Redmi/rodin/rodin:15/AP3A.240905.015.A2/OS4.0.5.0.XOJCN:user/release-keys
PRIVATE_BUILD_DESC := miodm_rodin-user 15 AP3A.240905.015.A2 OS4.0.5.0.XOJCN release-keys

PRODUCT_BUILD_PROP_OVERRIDES += \
    TARGET_DEVICE=rodin \
    PRODUCT_NAME=rodin \
    PRIVATE_BUILD_DESC="$(PRIVATE_BUILD_DESC)"
