#!/bin/sh
# Extract stock WCNSS, modem (MPSS), ADSP and Venus firmware + Wi-Fi NV
# calibration read-only from the device's own modem/vendor partitions, then
# bring up remoteproc. Firmware is copied to /lib/firmware (paths expected by
# the msm8917 mainline remoteproc nodes).
set -eu

FW_DIR="/lib/firmware"
PETTYL_NV_DIR="$FW_DIR/qcom/msm8917/motorola/pettyl"
PETTYL_NV="$PETTYL_NV_DIR/WCNSS_qcom_wlan_nv.bin"
PRIMA_DIR="$FW_DIR/wlan/prima"
NORA_COMPAT_DIR="$FW_DIR/qcom/msm8917/motorola/nora"

extract_modem_fw=0
if [ ! -f "$FW_DIR/wcnss.mdt" ] || [ ! -f "$FW_DIR/mba.mbn" ] || \
   [ ! -f "$FW_DIR/modem.mdt" ] || [ ! -f "$FW_DIR/adsp.mdt" ] || \
   [ ! -f "$FW_DIR/venus.mdt" ]; then
	extract_modem_fw=1
fi

extract_nv=0
if [ ! -f "$PETTYL_NV" ]; then
	extract_nv=1
fi

if [ "$extract_modem_fw" -eq 1 ] || [ "$extract_nv" -eq 1 ]; then
	tmp_m="$(mktemp -d)"
	tmp_v="$(mktemp -d)"
	cleanup() {
		umount "$tmp_m" 2>/dev/null || true
		umount "$tmp_v" 2>/dev/null || true
		rmdir "$tmp_m" "$tmp_v" 2>/dev/null || true
	}
	trap cleanup EXIT

	mkdir -p "$PETTYL_NV_DIR" "$PRIMA_DIR" "$NORA_COMPAT_DIR"

	if [ "$extract_modem_fw" -eq 1 ] && [ -e /dev/disk/by-partlabel/modem ]; then
		mount -o ro /dev/disk/by-partlabel/modem "$tmp_m"
		# WCNSS (Pronto/remoteproc) + MPSS/modem + ADSP + Venus (video)
		cp -f "$tmp_m"/image/wcnss.* "$FW_DIR/" 2>/dev/null || true
		cp -f "$tmp_m"/image/mba.mbn "$FW_DIR/" 2>/dev/null || true
		cp -f "$tmp_m"/image/modem.* "$FW_DIR/" 2>/dev/null || true
		cp -f "$tmp_m"/image/adsp.* "$FW_DIR/" 2>/dev/null || true
		cp -f "$tmp_m"/image/venus.* "$FW_DIR/" 2>/dev/null || true
		umount "$tmp_m"
	fi

	if [ "$extract_nv" -eq 1 ] && [ -e /dev/disk/by-partlabel/vendor ]; then
		mount -o ro /dev/disk/by-partlabel/vendor "$tmp_v"
		cp -f "$tmp_v/etc/wifi/WCNSS_qcom_wlan_nv.bin" "$PETTYL_NV"
		umount "$tmp_v"
	fi
fi

if [ -f "$PETTYL_NV" ]; then
	mkdir -p "$PRIMA_DIR" "$NORA_COMPAT_DIR"
	[ -e "$PRIMA_DIR/WCNSS_qcom_wlan_nv.bin" ] || \
		ln -s "$PETTYL_NV" "$PRIMA_DIR/WCNSS_qcom_wlan_nv.bin"
	# Compatibility symlink for older DTBs still pointing at motorola/nora
	[ -e "$NORA_COMPAT_DIR/WCNSS_qcom_wlan_nv.bin" ] || \
		ln -s "$PETTYL_NV" "$NORA_COMPAT_DIR/WCNSS_qcom_wlan_nv.bin"
fi

# Start remoteprocs (WCNSS, ADSP, MPSS/modem) if offline
for rp in /sys/class/remoteproc/remoteproc*; do
	[ -f "$rp/state" ] || continue
	if [ "$(cat "$rp/state")" != "running" ]; then
		echo start > "$rp/state" || true
	fi
done

# Give WCNSS SMD channel a moment, then load wcn36xx
sleep 1
modprobe wcn36xx || true
