#!/bin/bash
# ==============================================================================
# check-deps.sh
# Verifica las dependencias del host según el flujo solicitado.
#
# Uso:
#   ./scripts/check-deps.sh [all|pmos|kernel|lk2nd|system|flash]
# ==============================================================================
set -euo pipefail

# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

MODE="${1:-all}"
MISSING=0

check() {
    local tool="$1"
    local hint="$2"
    local optional="${3:-required}"
    local found
    if found="$(find_tool "$tool")"; then
        printf '  [OK]   %-22s %s\n' "$tool" "$found"
    elif [ "$optional" = "optional" ]; then
        printf '  [WARN] %-22s no encontrado (opcional; paquete: %s)\n' "$tool" "$hint"
    else
        printf '  [FAIL] %-22s faltante (instala: %s)\n' "$tool" "$hint"
        MISSING=$((MISSING + 1))
    fi
}

check_common() {
    log "Verificando herramientas comunes..."
    check git "git"
    check sha512sum "coreutils"
    check tar "tar"
    check gzip "gzip"
    check curl "curl (o wget)" optional
}

check_pmos() {
    log "Verificando dependencias para flujo pmbootstrap/postmarketOS..."
    if find_tool pmbootstrap >/dev/null; then
        local ver
        ver="$(pmbootstrap --version 2>/dev/null | head -n1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo '0.0.0')"
        if version_ge "$ver" "$PMBOOTSTRAP_MIN_VERSION"; then
            printf '  [OK]   %-22s %s (>= %s)\n' "pmbootstrap" "$ver" "$PMBOOTSTRAP_MIN_VERSION"
        else
            printf '  [FAIL] %-22s %s (< %s; actualiza pmbootstrap)\n' "pmbootstrap" "$ver" "$PMBOOTSTRAP_MIN_VERSION"
            MISSING=$((MISSING + 1))
        fi
    else
        printf '  [FAIL] %-22s faltante (instala: pmbootstrap >= %s)\n' "pmbootstrap" "$PMBOOTSTRAP_MIN_VERSION"
        MISSING=$((MISSING + 1))
    fi
    check python3 "python3"
    check sudo "sudo" optional
    check img2simg "android-sdk-libsparse-utils / android-tools" optional
}

check_kernel() {
    log "Verificando dependencias para compilación standalone del kernel..."
    check make "make / build-essential"
    check patch "patch"
    check clang "clang"
    check lld "lld"
    check llvm-ar "llvm"
    check dtc "device-tree-compiler"
    check bison "bison"
    check flex "flex"
    check bc "bc"
    check perl "perl"
    check python3 "python3"
    check pahole "dwarves / pahole" optional
    check zstd "zstd" optional
}

check_lk2nd() {
    log "Verificando dependencias para compilación de lk2nd ($LK2ND_TARGET)..."
    check make "make / build-essential"
    check "${LK2ND_TOOLCHAIN_PREFIX}gcc" "gcc-arm-none-eabi"
    check dtc "device-tree-compiler"
    check cpp "cpp / build-essential"
    check python3 "python3"
}

check_system() {
    log "Verificando dependencias para empaquetado de imagen userdata sparse..."
    check img2simg "android-sdk-libsparse-utils / android-tools"
    check mkfs.ext4 "e2fsprogs"
}

check_flash() {
    log "Verificando dependencias para flasheo por fastboot..."
    check fastboot "fastboot / android-tools"
}

case "$MODE" in
    all)
        check_common
        check_pmos
        check_kernel
        check_lk2nd
        check_system
        check_flash
        ;;
    pmos)
        check_common
        check_pmos
        ;;
    kernel)
        check_common
        check_kernel
        ;;
    lk2nd)
        check_common
        check_lk2nd
        ;;
    system)
        check_system
        ;;
    flash)
        check_flash
        ;;
    -h|--help)
        sed -n '2,8p' "$0"
        exit 0
        ;;
    *)
        die "Modo desconocido: $MODE (usa: all|pmos|kernel|lk2nd|system|flash)"
        ;;
esac

if [ "$MISSING" -gt 0 ]; then
    die "Faltan $MISSING dependencia(s) requerida(s) para el modo '$MODE'."
fi

log "Todas las dependencias requeridas para '$MODE' están disponibles."
