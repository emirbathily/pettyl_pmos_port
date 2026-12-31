#!/bin/bash
# ==============================================================================
# build-lk2nd.sh
# Clona/usa lk2nd en la versión fijada (versions.env: LK2ND_REF), integra el
# DTS de Motorola Moto E5 Play Go (pettyl) de forma idempotente en
# device/dts/msm8952/rules.mk (sin sobrescribir otros dispositivos), y compila
# el bootloader completo `lk2nd-msm8952` (dist/lk2nd/lk2nd.img + DTB).
#
# Variables de entorno opcionales:
#   LK2ND_SRC  Ruta a un árbol lk2nd existente (si no se define, se clona en .work/)
#   LK2ND_REF  Tag/commit de lk2nd a usar (override de versions.env)
#   JOBS       Número de hilos paralelos (default: nproc)
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

JOBS="${JOBS:-$(nproc_safe)}"
LK2ND_REF="${LK2ND_REF:-$LK2ND_REF}"
LK2ND_DTS_SRC="$PORT_DIR/lk2nd/device/dts/msm8952/$DEVICE_DTB_NAME.dts"
OUT_DIR="$DIST_DIR/lk2nd"

"$LIB_DIR/check-deps.sh" lk2nd
[ -f "$LK2ND_DTS_SRC" ] || die "DTS de lk2nd no encontrado: $LK2ND_DTS_SRC"

if [ -n "${LK2ND_SRC:-}" ]; then
    [ -d "$LK2ND_SRC" ] || die "LK2ND_SRC no existe: $LK2ND_SRC"
    log "Usando árbol lk2nd existente: $LK2ND_SRC"
else
    LK2ND_SRC="$WORK_DIR/lk2nd"
    mkdir -p "$WORK_DIR"
    if [ ! -d "$LK2ND_SRC/.git" ]; then
        log "Clonando lk2nd ($LK2ND_REF) con HTTP/1.1 en $LK2ND_SRC ..."
        git_http11 clone --depth 1 --branch "$LK2ND_REF" "$LK2ND_REPO_URL" "$LK2ND_SRC"
    else
        log "Usando caché de lk2nd en $LK2ND_SRC"
    fi
fi

RULES_MK="$LK2ND_SRC/lk2nd/device/dts/msm8952/rules.mk"
DTS_DEST_DIR="$LK2ND_SRC/lk2nd/device/dts/msm8952"
[ -f "$RULES_MK" ] || die "No se encontró $RULES_MK (¿árbol lk2nd válido?)."

# 1. Copiar DTS de pettyl
log "Copiando $DEVICE_DTB_NAME.dts en $DTS_DEST_DIR ..."
cp "$LK2ND_DTS_SRC" "$DTS_DEST_DIR/$DEVICE_DTB_NAME.dts"

# 2. Registrar DTB en rules.mk de forma idempotente (sin destruir otras entradas)
if ! grep -q "$DEVICE_DTB_NAME.dtb" "$RULES_MK"; then
    log "Registrando $DEVICE_DTB_NAME.dtb en $RULES_MK ..."
    python3 - "$RULES_MK" "$DEVICE_DTB_NAME.dtb" <<'PY'
import sys
path, dtb = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()
marker = "ADTBS += \\\n"
entry = f"\t$(LOCAL_DIR)/{dtb} \\\n"
if marker not in text:
    raise SystemExit(f"No se encontró '{marker.strip()}' en {path}")
updated = text.replace(marker, marker + entry, 1)
with open(path, "w", encoding="utf-8") as f:
    f.write(updated)
PY
fi

# 3. Compilar lk2nd completo
log "Compilando $LK2ND_TARGET con TOOLCHAIN_PREFIX=$LK2ND_TOOLCHAIN_PREFIX ($JOBS hilos)..."
make -C "$LK2ND_SRC" \
    TOOLCHAIN_PREFIX="$LK2ND_TOOLCHAIN_PREFIX" \
    -j"$JOBS" \
    "$LK2ND_TARGET"

BUILD_OUT="$LK2ND_SRC/build-$LK2ND_TARGET"
[ -f "$BUILD_OUT/lk2nd.img" ] || die "No se generó $BUILD_OUT/lk2nd.img"

mkdir -p "$OUT_DIR"
cp "$BUILD_OUT/lk2nd.img" "$OUT_DIR/lk2nd.img"

# Copiar DTB compilado si existe en la salida de lk2nd
DTB_OUT="$(find "$BUILD_OUT" -name "${DEVICE_DTB_NAME}.dtb" -print -quit 2>/dev/null || true)"
if [ -n "$DTB_OUT" ] && [ -f "$DTB_OUT" ]; then
    cp "$DTB_OUT" "$OUT_DIR/$DEVICE_DTB_NAME.dtb"
fi

log "lk2nd compilado correctamente:"
ls -lh "$OUT_DIR/"
