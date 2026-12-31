#!/bin/bash
# ==============================================================================
# build-all.sh
# Orquestador del port motorola-pettyl.
#
# Modos:
#   pmos        (default) Prepara pmbootstrap + pmaports + chroot, compila
#               kernel y device package, genera boot.img/rootfs (build-pmos.sh)
#               y crea dist/out-test/userdata-sparse.img.
#   standalone  Compila kernel standalone (build-kernel.sh) + lk2nd
#               (build-lk2nd.sh). Empaqueta userdata-sparse.img solo si se
#               indica ROOTFS_IMG o ROOTFS_DIR.
#   all         Ejecuta pmos + standalone kernel + lk2nd + userdata-sparse.img.
#
# Opciones:
#   --mode <pmos|standalone|all>
#   --skip-lk2nd
#   --skip-kernel
#   --skip-system
#   -h, --help
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

MODE="pmos"
SKIP_LK2ND=0
SKIP_KERNEL=0
SKIP_SYSTEM=0

usage() {
    sed -n '2,20p' "$0"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --mode)
            [ $# -ge 2 ] || die "--mode requiere un argumento: pmos|standalone|all"
            MODE="$2"
            shift 2
            ;;
        --skip-lk2nd)  SKIP_LK2ND=1; shift ;;
        --skip-kernel) SKIP_KERNEL=1; shift ;;
        --skip-system) SKIP_SYSTEM=1; shift ;;
        -h|--help)     usage; exit 0 ;;
        *)             die "Opción desconocida: $1 (usa --help)" ;;
    esac
done

log "Iniciando build-all.sh (modo: $MODE)..."

case "$MODE" in
    pmos)
        "$LIB_DIR/build-pmos.sh"
        if [ "$SKIP_LK2ND" != "1" ]; then
            "$LIB_DIR/build-lk2nd.sh"
        fi
        if [ "$SKIP_SYSTEM" != "1" ]; then
            "$LIB_DIR/build-system.sh"
        fi
        ;;
    standalone)
        if [ "$SKIP_KERNEL" != "1" ]; then
            "$LIB_DIR/build-kernel.sh"
        fi
        if [ "$SKIP_LK2ND" != "1" ]; then
            "$LIB_DIR/build-lk2nd.sh"
        fi
        if [ "$SKIP_SYSTEM" != "1" ]; then
            if [ -n "${ROOTFS_IMG:-}" ] || [ -n "${ROOTFS_DIR:-}" ] || [ -f "$DIST_DIR/pmos/$DEVICE_FULL.img" ]; then
                "$LIB_DIR/build-system.sh"
            else
                warn "Omitiendo build-system.sh: no se definió ROOTFS_IMG/ROOTFS_DIR ni existe dist/pmos/$DEVICE_FULL.img."
            fi
        fi
        ;;
    all)
        "$LIB_DIR/build-pmos.sh"
        if [ "$SKIP_KERNEL" != "1" ]; then
            "$LIB_DIR/build-kernel.sh"
        fi
        if [ "$SKIP_LK2ND" != "1" ]; then
            "$LIB_DIR/build-lk2nd.sh"
        fi
        if [ "$SKIP_SYSTEM" != "1" ]; then
            "$LIB_DIR/build-system.sh"
        fi
        ;;
    *)
        die "Modo inválido: $MODE (usa: pmos|standalone|all)"
        ;;
esac

log "Flujo '$MODE' completado. Artefactos en: $DIST_DIR"
