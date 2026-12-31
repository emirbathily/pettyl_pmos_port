#!/bin/bash
# ==============================================================================
# flash-fastboot.sh
# Utilidad opcional y segura para flashear el Motorola Moto E5 Play Go (pettyl)
# por fastboot (en modo lk2nd). NO asume que el dispositivo esté conectado.
#
# Uso:
#   ./scripts/flash-fastboot.sh [--dry-run] [--yes] <lk2nd|boot|rootfs|all|info>
#
# IMPORTANTE sobre lk2nd:
#   - Cuando el teléfono está en fastboot de *lk2nd*, `fastboot flash boot boot.img`
#     escribe el kernel/boot.img en el offset correcto sin sobrescribir lk2nd.
#   - NUNCA ejecutes `fastboot flash boot lk2nd.img` estando en lk2nd salvo que
#     quieras reemplazar el propio lk2nd (o desde el bootloader stock/EDL).
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

DRY_RUN=0
ASSUME_YES=0
TARGET=""

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --yes|-y)  ASSUME_YES=1; shift ;;
        lk2nd|boot|rootfs|all|info)
            TARGET="$1"; shift ;;
        -h|--help)
            sed -n '2,14p' "$0"
            exit 0
            ;;
        *)
            die "Argumento desconocido: $1 (usa --help)"
            ;;
    esac
done

[ -n "$TARGET" ] || die "Debes indicar un objetivo: info | lk2nd | boot | rootfs | all"

"$LIB_DIR/check-deps.sh" flash
FASTBOOT_BIN="$(find_tool fastboot)"

run_fb() {
    if [ "$DRY_RUN" = "1" ]; then
        log "[DRY-RUN] $FASTBOOT_BIN $*"
    else
        "$FASTBOOT_BIN" "$@"
    fi
}

check_device() {
    if [ "$DRY_RUN" = "1" ]; then
        log "[DRY-RUN] Omitiendo comprobación de dispositivo conectado."
        return 0
    fi
    local devices
    devices="$("$FASTBOOT_BIN" devices 2>/dev/null || true)"
    [ -n "$devices" ] || die "No se detectó ningún dispositivo en fastboot. Conecta pettyl en modo lk2nd fastboot e inténtalo de nuevo."
    log "Dispositivo(s) detectado(s):"
    printf '%s\n' "$devices"
}

confirm() {
    local msg="$1"
    if [ "$DRY_RUN" = "1" ] || [ "$ASSUME_YES" = "1" ]; then
        return 0
    fi
    read -r -p "$msg [s/N]: " ans
    case "$ans" in
        s|S|si|SI|y|Y|yes|YES) ;;
        *) die "Operación cancelada por el usuario." ;;
    esac
}

BOOT_IMG="${BOOT_IMG:-$DIST_DIR/pmos/boot.img}"
ROOTFS_SPARSE="${ROOTFS_SPARSE:-$DIST_DIR/out-test/userdata-sparse.img}"
LK2ND_IMG="${LK2ND_IMG:-$DIST_DIR/lk2nd/lk2nd.img}"

check_device

case "$TARGET" in
    info)
        run_fb getvar product
        run_fb getvar version-bootloader
        run_fb getvar is-lk2nd
        ;;
    lk2nd)
        [ -f "$LK2ND_IMG" ] || die "No existe $LK2ND_IMG. Ejecuta ./scripts/build-lk2nd.sh primero."
        confirm "Se flasheará lk2nd ($LK2ND_IMG) en la partición 'boot'. ¿Continuar?"
        run_fb flash boot "$LK2ND_IMG"
        ;;
    boot)
        [ -f "$BOOT_IMG" ] || die "No existe $BOOT_IMG. Ejecuta ./scripts/build-pmos.sh primero."
        confirm "Se flasheará $BOOT_IMG en la partición 'boot' (modo lk2nd fastboot). ¿Continuar?"
        run_fb flash boot "$BOOT_IMG"
        ;;
    rootfs)
        [ -f "$ROOTFS_SPARSE" ] || die "No existe $ROOTFS_SPARSE. Ejecuta ./scripts/build-system.sh primero."
        confirm "Se flasheará $ROOTFS_SPARSE en 'userdata' (borra datos previos). ¿Continuar?"
        run_fb flash userdata "$ROOTFS_SPARSE"
        ;;
    all)
        [ -f "$BOOT_IMG" ] || die "No existe $BOOT_IMG. Ejecuta ./scripts/build-pmos.sh primero."
        [ -f "$ROOTFS_SPARSE" ] || die "No existe $ROOTFS_SPARSE. Ejecuta ./scripts/build-system.sh primero."
        confirm "Se flashearán boot ($BOOT_IMG) y userdata ($ROOTFS_SPARSE). NO sobrescribe lk2nd si estás en fastboot de lk2nd. ¿Continuar?"
        run_fb flash boot "$BOOT_IMG"
        run_fb flash userdata "$ROOTFS_SPARSE"
        ;;
esac

log "Operación '$TARGET' finalizada."
