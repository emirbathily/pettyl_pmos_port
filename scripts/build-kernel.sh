#!/bin/bash
# ==============================================================================
# build-kernel.sh
# Compila el kernel Linux 7.1.3-msm89x7 para motorola-pettyl en modo standalone
# (sin chroot de pmbootstrap): descarga/verifica el tarball fijado si KERNEL_SRC
# no existe, aplica el DTS + driver de panel hlt-534-v0 de forma idempotente,
# ejecuta olddefconfig, compila Image.gz/vmlinuz, módulos y DTBs, e instala
# los artefactos en dist/boot y dist/modules.
#
# Variables de entorno opcionales:
#   KERNEL_SRC  Ruta al árbol fuente del kernel (si no existe, se descarga en .work/)
#   JOBS        Número de hilos paralelos (default: nproc)
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

JOBS="${JOBS:-$(nproc_safe)}"
CONFIG_SRC="$PORT_DIR/config-postmarketos-qcom-msm89x7.aarch64"
DEVICE_DIR="$PORT_DIR/device/$DEVICE_FULL"
DTS_SRC="$DEVICE_DIR/$DEVICE_DTB_NAME.dts"
DRV_SRC="$DEVICE_DIR/$PANEL_DRIVER_NAME.c"
KERNEL_PATCH_DIR="$PORT_DIR/patches/kernel"
BOOT_DIST="$DIST_DIR/boot"
MOD_DIST="$DIST_DIR/modules"

"$LIB_DIR/check-deps.sh" kernel

[ -f "$CONFIG_SRC" ] || die "Configuración del kernel no encontrada: $CONFIG_SRC"
[ -f "$DTS_SRC" ]    || die "DTS no encontrado: $DTS_SRC"
[ -f "$DRV_SRC" ]    || die "Driver de panel no encontrado: $DRV_SRC"
[ -d "$KERNEL_PATCH_DIR" ] || die "Directorio de parches del kernel no encontrado: $KERNEL_PATCH_DIR"

# Localizar o descargar/verificar el árbol fuente del kernel fijado
if [ -n "${KERNEL_SRC:-}" ]; then
    [ -d "$KERNEL_SRC" ] || die "KERNEL_SRC no existe: $KERNEL_SRC"
    log "Usando árbol fuente existente: $KERNEL_SRC"
else
    mkdir -p "$WORK_DIR/src"
    TARBALL_PATH="$WORK_DIR/src/$KERNEL_TARBALL"
    KERNEL_SRC="$WORK_DIR/src/$KERNEL_SRC_DIRNAME"
    fetch_file "$KERNEL_TARBALL_URL" "$TARBALL_PATH" "$KERNEL_TARBALL_SHA512"
    if [ ! -d "$KERNEL_SRC" ]; then
        log "Extrayendo $KERNEL_TARBALL en $WORK_DIR/src ..."
        tar -xzf "$TARBALL_PATH" -C "$WORK_DIR/src"
    fi
    [ -d "$KERNEL_SRC" ] || die "No se encontró el directorio extraído esperado: $KERNEL_SRC"
fi

mkdir -p "$BOOT_DIST/dtbs" "$MOD_DIST"

# 0. Aplicar parches del kernel de forma idempotente
PATCH_FOUND=0
for patch_file in "$KERNEL_PATCH_DIR"/*.patch; do
    [ -f "$patch_file" ] || continue
    PATCH_FOUND=1
    patch_name="$(basename "$patch_file")"
    if patch -d "$KERNEL_SRC" -p1 --fuzz=0 -N --dry-run -s -i "$patch_file" >/dev/null 2>&1; then
        log "Aplicando parche $patch_name ..."
        patch -d "$KERNEL_SRC" -p1 --fuzz=0 -N -i "$patch_file"
    elif patch -d "$KERNEL_SRC" -p1 -R --dry-run -s -i "$patch_file" >/dev/null 2>&1; then
        log "Parche ya aplicado: $patch_name"
    else
        die "El parche $patch_name no aplica ni está aplicado en $KERNEL_SRC"
    fi
done
[ "$PATCH_FOUND" = "1" ] || die "No se encontraron parches .patch en $KERNEL_PATCH_DIR"

# 1. Aplicar DTS de pettyl de forma idempotente
DTS_DEST_DIR="$KERNEL_SRC/arch/arm64/boot/dts/qcom"
DTS_MAKEFILE="$DTS_DEST_DIR/Makefile"
[ -d "$DTS_DEST_DIR" ] || die "Directorio DTS no encontrado: $DTS_DEST_DIR"

log "Aplicando DTS $DEVICE_DTB_NAME.dts ..."
cp "$DTS_SRC" "$DTS_DEST_DIR/$DEVICE_DTB_NAME.dts"
ensure_line_in_file \
    "$DEVICE_DTB_NAME.dtb" \
    "dtb-\$(CONFIG_ARCH_QCOM)	+= $DEVICE_DTB_NAME.dtb" \
    "$DTS_MAKEFILE"

# 2. Aplicar driver de panel hlt-534-v0 de forma idempotente
PANEL_DIR="$KERNEL_SRC/drivers/gpu/drm/panel/msm89x7-generated"
PANEL_KCONFIG="$PANEL_DIR/Kconfig"
PANEL_MAKEFILE="$PANEL_DIR/Makefile"
[ -d "$PANEL_DIR" ] || die "Directorio de paneles msm89x7 no encontrado: $PANEL_DIR"

log "Aplicando driver de panel $PANEL_DRIVER_NAME.c ($PANEL_KCONFIG_SYM) ..."
cp "$DRV_SRC" "$PANEL_DIR/$PANEL_DRIVER_NAME.c"
if ! grep -q "$PANEL_KCONFIG_SYM" "$PANEL_KCONFIG"; then
    if grep -q "^endmenu$" "$PANEL_KCONFIG"; then
        sed -i '/^endmenu$/i\
config '"$PANEL_KCONFIG_SYM"'\
	tristate "Motorola HLT 534 v0 panel"\
	default DRM_PANEL_MSM89X7_GENERATED\
' "$PANEL_KCONFIG"
    else
        printf '\nconfig %s\n\ttristate "Motorola HLT 534 v0 panel"\n\tdefault DRM_PANEL_MSM89X7_GENERATED\n' \
            "$PANEL_KCONFIG_SYM" >> "$PANEL_KCONFIG"
    fi
fi
grep -q "$PANEL_KCONFIG_SYM" "$PANEL_KCONFIG" || die "No se pudo registrar $PANEL_KCONFIG_SYM en $PANEL_KCONFIG"
ensure_line_in_file \
    "$PANEL_DRIVER_NAME.o" \
    "obj-\$(CONFIG_$PANEL_KCONFIG_SYM) += $PANEL_DRIVER_NAME.o" \
    "$PANEL_MAKEFILE"

# 3. Configuración del kernel y compilación completa
log "Copiando configuración y ejecutando olddefconfig..."
cp "$CONFIG_SRC" "$KERNEL_SRC/.config"
make -C "$KERNEL_SRC" ARCH=arm64 LLVM=1 olddefconfig

if ! grep -qE "^CONFIG_${PANEL_KCONFIG_SYM}=[ym]$" "$KERNEL_SRC/.config"; then
    die "CONFIG_${PANEL_KCONFIG_SYM} no quedó habilitado tras olddefconfig."
fi

log "Compilando kernel (Image.gz), módulos y DTBs con $JOBS hilo(s)..."
make -C "$KERNEL_SRC" ARCH=arm64 LLVM=1 -j"$JOBS" Image.gz modules dtbs

# 4. Exportar artefactos
log "Instalando artefactos en $DIST_DIR ..."
rm -rf "$MOD_DIST"
mkdir -p "$MOD_DIST"

if [ -f "$KERNEL_SRC/arch/arm64/boot/Image.gz" ]; then
    cp "$KERNEL_SRC/arch/arm64/boot/Image.gz" "$BOOT_DIST/vmlinuz"
elif [ -f "$KERNEL_SRC/arch/arm64/boot/Image" ]; then
    gzip -9 -c "$KERNEL_SRC/arch/arm64/boot/Image" > "$BOOT_DIST/vmlinuz"
else
    die "No se generó Image.gz ni Image en $KERNEL_SRC/arch/arm64/boot/"
fi

if [ -f "$KERNEL_SRC/arch/arm64/boot/vmlinuz.efi" ]; then
    cp "$KERNEL_SRC/arch/arm64/boot/vmlinuz.efi" "$BOOT_DIST/vmlinuz.efi"
elif [ -f "$KERNEL_SRC/arch/arm64/boot/Image.gz.efi" ]; then
    cp "$KERNEL_SRC/arch/arm64/boot/Image.gz.efi" "$BOOT_DIST/vmlinuz.efi"
fi

[ -f "$DTS_DEST_DIR/$DEVICE_DTB_NAME.dtb" ] || die "No se generó $DEVICE_DTB_NAME.dtb"
cp "$DTS_DEST_DIR/$DEVICE_DTB_NAME.dtb" "$BOOT_DIST/dtbs/"
cp "$KERNEL_SRC/.config" "$BOOT_DIST/kernel.config"

make -C "$KERNEL_SRC" ARCH=arm64 LLVM=1 \
    INSTALL_MOD_PATH="$MOD_DIST" \
    INSTALL_MOD_STRIP=1 \
    modules_install

# Limpiar symlinks de build/source que apuntan al host
rm -f "$MOD_DIST"/lib/modules/*/build "$MOD_DIST"/lib/modules/*/source

# Guardar también DTB concatenado para pruebas rápidas con boot.img
cat "$BOOT_DIST/vmlinuz" "$BOOT_DIST/dtbs/$DEVICE_DTB_NAME.dtb" > "$BOOT_DIST/vmlinuz-dtb"

log "Kernel compilado correctamente:"
ls -lh "$BOOT_DIST/vmlinuz" "$BOOT_DIST/vmlinuz-dtb" "$BOOT_DIST/dtbs/$DEVICE_DTB_NAME.dtb"
