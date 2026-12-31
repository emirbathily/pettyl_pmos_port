#!/bin/bash
# ==============================================================================
# build-pmos.sh
# Compila los paquetes postmarketOS (crossdirect parcheado,
# linux-postmarketos-qcom-msm89x7 y device-motorola-pettyl), genera
# la imagen de instalación con `pmbootstrap install` y exporta los artefactos
# resultantes a dist/pmos/.
#
# Variables de entorno opcionales:
#   PMB_SKIP_SETUP  Si vale 1, omite setup-pmbootstrap.sh
#   PMB_SKIP_BUILD  Si vale 1, omite `pmbootstrap build`
#   PMB_BUILD_ARGS  Argumentos extra para cada `pmbootstrap build`
#   PMB_INSTALL_ARGS Argumentos extra para `pmbootstrap install`
#   PMOS_PASSWORD   Contraseña no interactiva (si no se da, pmbootstrap la pedirá)
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

PMB_SKIP_SETUP="${PMB_SKIP_SETUP:-0}"
PMB_SKIP_BUILD="${PMB_SKIP_BUILD:-0}"
OUT_DIR="$DIST_DIR/pmos"

"$LIB_DIR/check-deps.sh" pmos

if [ "$PMB_SKIP_SETUP" != "1" ]; then
    "$LIB_DIR/setup-pmbootstrap.sh"
fi

if [ "$PMB_SKIP_BUILD" != "1" ]; then
    log "Compilando crossdirect parcheado (x86_64 nativo) con pmbootstrap..."
    # shellcheck disable=SC2086
    pmb build --arch=x86_64 --force ${PMB_BUILD_ARGS:-} crossdirect

    log "Compilando kernel $KERNEL_PKGNAME (aarch64) con pmbootstrap..."
    # shellcheck disable=SC2086
    pmb build --arch=aarch64 --force ${PMB_BUILD_ARGS:-} "$KERNEL_PKGNAME"

    log "Compilando paquete device-$DEVICE_FULL (aarch64) con pmbootstrap..."
    # shellcheck disable=SC2086
    pmb build --arch=aarch64 --force ${PMB_BUILD_ARGS:-} "device-$DEVICE_FULL"
fi

log "Generando imagen de postmarketOS con pmbootstrap install..."
# shellcheck disable=SC2086
if [ -n "${PMOS_PASSWORD:-}" ]; then
    pmb install --password "$PMOS_PASSWORD" ${PMB_INSTALL_ARGS:-}
else
    pmb install ${PMB_INSTALL_ARGS:-}
fi

mkdir -p "$OUT_DIR"
log "Exportando artefactos (boot.img, rootfs, vmlinuz, initramfs) a $OUT_DIR ..."
pmb export "$OUT_DIR"

log "Artefactos exportados en $OUT_DIR:"
ls -lh "$OUT_DIR/"
