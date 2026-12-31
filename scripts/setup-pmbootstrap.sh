#!/bin/bash
# ==============================================================================
# setup-pmbootstrap.sh
# Prepara un entorno reproducible y aislado de pmbootstrap + pmaports + chroot
# con el overlay de motorola-pettyl, el kernel linux-postmarketos-qcom-msm89x7
# y el parche local de crossdirect (sin modificar ~/.config/pmbootstrap_v3.cfg).
#
# Variables de entorno opcionales:
#   PMB_WORK        Directorio de trabajo de pmbootstrap (default: $WORK_DIR/pmb)
#   PMB_CONFIG      Archivo pmbootstrap_v3.cfg aislado (default: $WORK_DIR/pmbootstrap.cfg)
#   PMAPORTS_DIR    Ruta al repo pmaports (default: $WORK_DIR/pmaports)
#   PMAPORTS_REF    Commit/tag de pmaports a fijar (override de versions.env)
#   PMOS_UI         Interfaz de usuario (default: console)
#   PMOS_USER       Usuario inicial de la imagen (default: user)
#   PMB_SKIP_INIT   Si vale 1, omite la generación de pmbootstrap.cfg
#   PMB_SKIP_CHROOT Si vale 1, omite la inicialización del chroot
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

PMAPORTS_REF="${PMAPORTS_REF:-}"
PMOS_UI="${PMOS_UI:-$PMOS_DEFAULT_UI}"
PMOS_USER="${PMOS_USER:-$PMOS_DEFAULT_USER}"
PMB_SKIP_INIT="${PMB_SKIP_INIT:-0}"
PMB_SKIP_CHROOT="${PMB_SKIP_CHROOT:-0}"

"$LIB_DIR/check-deps.sh" pmos

mkdir -p "$WORK_DIR" "$(dirname "$PMAPORTS_DIR")"

# No poblar PMB_WORK con pmaports ni dejar un PMB_WORK sin archivo `version`.
if [ -d "$PMB_WORK" ] && [ ! -f "$PMB_WORK/version" ] && [ -n "$(ls -A "$PMB_WORK" 2>/dev/null)" ]; then
    die "PMB_WORK ($PMB_WORK) existe y no está vacío, pero no tiene archivo 'version'.
Muévelo o límpialo antes de continuar."
fi

# 1. Clonar o actualizar pmaports
if [ ! -d "$PMAPORTS_DIR/.git" ]; then
    log "Clonando pmaports ($PMAPORTS_BRANCH) con HTTP/1.1 en $PMAPORTS_DIR ..."
    git_http11 clone --branch "$PMAPORTS_BRANCH" --depth 1 "$PMAPORTS_REPO_URL" "$PMAPORTS_DIR"
else
    log "Usando pmaports existente en $PMAPORTS_DIR"
fi

if [ -n "$PMAPORTS_REF" ]; then
    log "Fijando pmaports en ref: $PMAPORTS_REF"
    git_http11 -C "$PMAPORTS_DIR" fetch --depth 1 origin "$PMAPORTS_REF" 2>/dev/null || true
    git -C "$PMAPORTS_DIR" checkout "$PMAPORTS_REF"
fi

# Normalizamos origin antes de aplicar el parche local de crossdirect (necesario
# con GCC 16: el fallback qemu de crossdirect debe pasar argv[0] con ruta
# absoluta para que GCC encuentre su cc1 en /usr/libexec).
CURRENT_ORIGIN="$(git -C "$PMAPORTS_DIR" remote get-url origin 2>/dev/null || true)"
if [ "$CURRENT_ORIGIN" = "https://gitlab.nura.eco/postmarketOS/pmaports.git" ] || \
   [ "$CURRENT_ORIGIN" = "https://gitlab.nura.eco/postmarketOS/pmaports.git/" ]; then
    log "Normalizando remote 'origin' de pmaports a $PMAPORTS_REPO_URL (requerido por pmbootstrap)..."
    git -C "$PMAPORTS_DIR" remote set-url origin "$PMAPORTS_REPO_URL"
fi

CROSSDIRECT_PMAPORTS_DIR="$PMAPORTS_DIR/cross/crossdirect"
CROSSDIRECT_PATCH="$PORT_DIR/patches/pmaports/0001-crossdirect-set-argv0-for-qemu-fallback.patch"
[ -f "$CROSSDIRECT_PATCH" ] || die "No existe el parche local de crossdirect: $CROSSDIRECT_PATCH"
log "Aplicando parche local de crossdirect (argv[0] absoluto para GCC 16)..."
if git -C "$PMAPORTS_DIR" apply --check "$CROSSDIRECT_PATCH" 2>/dev/null; then
    git -C "$PMAPORTS_DIR" apply "$CROSSDIRECT_PATCH"
    log "Parche de crossdirect aplicado."
elif git -C "$PMAPORTS_DIR" apply --reverse --check "$CROSSDIRECT_PATCH" 2>/dev/null; then
    log "Parche de crossdirect ya aplicado."
else
    die "No se pudo aplicar el parche de crossdirect en $CROSSDIRECT_PMAPORTS_DIR.
Comprueba que PMAPORTS_REF ($PMAPORTS_REF) coincide con la versión esperada de pmaports."
fi
(
    cd "$CROSSDIRECT_PMAPORTS_DIR"
    expected="$(awk '$2 == "crossdirect.c" {print $1}' APKBUILD)"
    [ -n "$expected" ] || die "No se encontró SHA512 para crossdirect.c en cross/crossdirect/APKBUILD."
    verify_sha512 "crossdirect.c" "$expected"
)

# 2. Detectar ubicación del paquete kernel en pmaports (community o testing)
KERNEL_PMAPORTS_DIR=""
for cat in community testing main; do
    if [ -d "$PMAPORTS_DIR/device/$cat/$KERNEL_PKGNAME" ]; then
        KERNEL_PMAPORTS_DIR="$PMAPORTS_DIR/device/$cat/$KERNEL_PKGNAME"
        break
    fi
done
if [ -z "$KERNEL_PMAPORTS_DIR" ]; then
    KERNEL_PMAPORTS_DIR="$PMAPORTS_DIR/device/testing/$KERNEL_PKGNAME"
    log "Paquete $KERNEL_PKGNAME no encontrado en pmaports; creando en $KERNEL_PMAPORTS_DIR"
fi
DEVICE_PMAPORTS_DIR="$PMAPORTS_DIR/device/testing/device-$DEVICE_FULL"

# 3. Sincronizar overlay del kernel y device-motorola-pettyl
log "Sincronizando overlay del kernel en $KERNEL_PMAPORTS_DIR ..."
mkdir -p "$KERNEL_PMAPORTS_DIR"
cp "$PORT_DIR/APKBUILD" "$KERNEL_PMAPORTS_DIR/APKBUILD"
cp "$PORT_DIR/config-postmarketos-qcom-msm89x7.aarch64" "$KERNEL_PMAPORTS_DIR/"
cp "$PORT_DIR/device/$DEVICE_FULL/$DEVICE_DTB_NAME.dts" "$KERNEL_PMAPORTS_DIR/"
cp "$PORT_DIR/device/$DEVICE_FULL/$PANEL_DRIVER_NAME.c" "$KERNEL_PMAPORTS_DIR/"

for patch_file in "$PORT_DIR"/patches/kernel/*.patch; do
    [ -f "$patch_file" ] || continue
    cp "$patch_file" "$KERNEL_PMAPORTS_DIR/"
done

log "Sincronizando paquete device-$DEVICE_FULL en $DEVICE_PMAPORTS_DIR ..."
mkdir -p "$DEVICE_PMAPORTS_DIR"
cp "$PORT_DIR/device/$DEVICE_FULL/APKBUILD" "$DEVICE_PMAPORTS_DIR/APKBUILD"
for f in 30-gpu-a300-firmware.files baloofilerc deviceinfo firefox-user.js modules-initfs pettyl-wcnss-fw.service pettyl-wcnss-fw.sh; do
    cp "$PORT_DIR/device/$DEVICE_FULL/$f" "$DEVICE_PMAPORTS_DIR/$f"
done

# 4. Verificar integridad de archivos locales declarados en los APKBUILDs
log "Verificando SHA512 de los archivos locales copiados..."
(
    cd "$KERNEL_PMAPORTS_DIR"
    for f in config-postmarketos-qcom-msm89x7.aarch64 "$DEVICE_DTB_NAME.dts" "$PANEL_DRIVER_NAME.c"; do
        expected="$(awk -v file="$f" '$2 == file {print $1}' APKBUILD)"
        [ -n "$expected" ] || die "No se encontró SHA512 para $f en APKBUILD del kernel."
        verify_sha512 "$f" "$expected"
    done
    for patch_file in "$PORT_DIR"/patches/kernel/*.patch; do
        [ -f "$patch_file" ] || continue
        f="$(basename "$patch_file")"
        expected="$(awk -v file="$f" '$2 == file {print $1}' APKBUILD)"
        [ -n "$expected" ] || die "No se encontró SHA512 para $f en APKBUILD del kernel."
        verify_sha512 "$f" "$expected"
    done
)
(
    cd "$DEVICE_PMAPORTS_DIR"
    for f in 30-gpu-a300-firmware.files baloofilerc deviceinfo firefox-user.js modules-initfs pettyl-wcnss-fw.service pettyl-wcnss-fw.sh; do
        expected="$(awk -v file="$f" '$2 == file {print $1}' APKBUILD)"
        [ -n "$expected" ] || die "No se encontró SHA512 para $f en device-$DEVICE_FULL/APKBUILD."
        verify_sha512 "$f" "$expected"
    done
)

# 5. Inicializar work folder y configuración aislada de pmbootstrap
if [ "$PMB_SKIP_INIT" != "1" ]; then
    log "Inicializando directorio de trabajo y config aislada de pmbootstrap..."
    mkdir -p "$PMB_WORK"
    if [ ! -f "$PMB_WORK/version" ]; then
        WORK_VERSION="$(python3 -c 'import pmb.config; print(pmb.config.work_version)' 2>/dev/null || echo 8)"
        printf '%s\n' "$WORK_VERSION" > "$PMB_WORK/version"
    fi

    JOBS="$(nproc_safe)"
    cat > "$PMB_CONFIG" <<EOF
[pmbootstrap]
aports = $PMAPORTS_DIR
ccache_size = 5G
device = $DEVICE_FULL
is_default_channel = True
jobs = $JOBS
ui = $PMOS_UI
user = $PMOS_USER
work = $PMB_WORK

[providers]

[mirrors]
EOF
    chmod 600 "$PMB_CONFIG"
    log "Config escrita en $PMB_CONFIG (work=$PMB_WORK, aports=$PMAPORTS_DIR, device=$DEVICE_FULL, jobs=$JOBS)."
else
    log "PMB_SKIP_INIT=1: omitiendo configuración de pmbootstrap."
fi

# 6. Inicializar chroot nativo (puede requerir sudo)
if [ "$PMB_SKIP_CHROOT" != "1" ]; then
    log "Inicializando chroot de pmbootstrap..."
    pmb chroot -- ls / >/dev/null
    log "Chroot listo."
else
    log "PMB_SKIP_CHROOT=1: omitiendo inicialización del chroot."
fi

log "Entorno pmbootstrap preparado correctamente."
log "Siguiente paso: ./scripts/build-pmos.sh"
