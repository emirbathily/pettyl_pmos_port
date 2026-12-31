# Reference entry for lk2nd/device/dts/msm8952/rules.mk.
# scripts/build-lk2nd.sh inserts msm8917-motorola-pettyl.dtb idempotently
# into the upstream rules.mk instead of overwriting the whole file.
LOCAL_DIR := $(GET_LOCAL_DIR)

ADTBS += \
	$(LOCAL_DIR)/msm8917-motorola-pettyl.dtb \
	$(LOCAL_DIR)/msm8917-mtp.dtb \
	$(LOCAL_DIR)/msm8917-xiaomi-common.dtb \
	$(LOCAL_DIR)/msm8917-xiaomi-riva.dtb
