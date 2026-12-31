#!/bin/bash
# ==============================================================================
# build-system.sh
# Convierte una imagen ext4/raw, reutiliza una imagen sparse de Android ya
# generada (por ejemplo, la exportada por pmbootstrap) o crea una imagen sparse
# desde un directorio rootfs real, lista para flashear en `userdata`
# (dist/out-test/userdata-sparse.img).
#
# Modos de operación (en orden de prioridad):
#   1) ROOTFS_IMG=/ruta/a/imagen.img  Convierte una imagen raw/ext4 existente o
#                                     copia una imagen sparse de Android tal cual.
#   2) ROOTFS_DIR=/ruta/a/directorio  Crea ext4 desde un directorio rootfs real
#                                     y lo convierte a sparse.
#   3) Sin argumentos                 Busca automáticamente la imagen exportada
#                                     por `build-pmos.sh` en dist/pmos/
#                                     (motorola-pettyl.img).
#
# NOTA: Ya NO se genera un rootfs falso/dummy de busybox; si no hay rootfs real
# disponible, el script falla con instrucciones claras.
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

OUT_DIR="$DIST_DIR/out-test"
OUT_SPARSE="$OUT_DIR/userdata-sparse.img"
ROOTFS_IMG="${ROOTFS_IMG:-}"
ROOTFS_DIR="${ROOTFS_DIR:-}"
RAW_TMP=""

cleanup() {
    if [ -n "$RAW_TMP" ] && [ -f "$RAW_TMP" ]; then
        rm -f "$RAW_TMP"
    fi
}
trap cleanup EXIT

"$LIB_DIR/check-deps.sh" system

IMG2SIMG_BIN="$(find_tool img2simg)"
MKFS_EXT4_BIN="$(find_tool mkfs.ext4)"

mkdir -p "$OUT_DIR"

is_android_sparse() {
    [ "$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n')" = "3aff26ed" ]
}

if [ -n "$ROOTFS_IMG" ] && [ -n "$ROOTFS_DIR" ]; then
    die "Define solo ROOTFS_IMG o ROOTFS_DIR, no ambos."
fi

if [ -z "$ROOTFS_IMG" ] && [ -z "$ROOTFS_DIR" ]; then
    CANDIDATE="$DIST_DIR/pmos/$DEVICE_FULL.img"
    if [ -f "$CANDIDATE" ]; then
        ROOTFS_IMG="$CANDIDATE"
        log "Usando imagen exportada por pmbootstrap: $ROOTFS_IMG"
    else
        die "No se especificó ROOTFS_IMG ni ROOTFS_DIR, y no existe $CANDIDATE.
Ejecuta primero:
  ./scripts/build-pmos.sh
o indica una fuente real:
  ROOTFS_IMG=/ruta/a/rootfs.img ./scripts/build-system.sh
  ROOTFS_DIR=/ruta/a/rootfs/    ./scripts/build-system.sh"
    fi
fi

if [ -n "$ROOTFS_DIR" ]; then
    [ -d "$ROOTFS_DIR" ] || die "ROOTFS_DIR no existe: $ROOTFS_DIR"
    log "Creando imagen ext4 raw desde $ROOTFS_DIR ..."
    size_mb="$(du -sm "$ROOTFS_DIR" | awk '{print $1}')"
    size_mb=$(( size_mb < 128 ? 128 : size_mb + 64 ))
    RAW_TMP="$(mktemp "$OUT_DIR/.userdata-raw.XXXXXX.img")"
    truncate -s "${size_mb}M" "$RAW_TMP"
    "$MKFS_EXT4_BIN" -q -F -L pmOS_root -d "$ROOTFS_DIR" "$RAW_TMP"
    ROOTFS_IMG="$RAW_TMP"
else
    [ -f "$ROOTFS_IMG" ] || die "ROOTFS_IMG no existe: $ROOTFS_IMG"
fi

if is_android_sparse "$ROOTFS_IMG"; then
    log "$ROOTFS_IMG ya está en formato sparse de Android; copiando sin recomprimir ..."
    cp --reflink=auto -f -- "$ROOTFS_IMG" "$OUT_SPARSE"
else
    log "Convirtiendo $ROOTFS_IMG a sparse con img2simg ..."
    "$IMG2SIMG_BIN" "$ROOTFS_IMG" "$OUT_SPARSE"
fi

log "Imagen sparse generada: $OUT_SPARSE"
ls -lh "$OUT_SPARSE"
