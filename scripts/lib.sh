#!/bin/bash
# Shared helpers for motorola-pettyl postmarketOS port scripts.
# Intended to be sourced, not executed directly.

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT_DIR="$(cd "$LIB_DIR/.." && pwd)"
WORK_DIR="${WORK_DIR:-$PORT_DIR/.work}"
DIST_DIR="${DIST_DIR:-$PORT_DIR/dist}"
PMB_WORK="${PMB_WORK:-$WORK_DIR/pmb}"
PMB_CONFIG="${PMB_CONFIG:-$WORK_DIR/pmbootstrap.cfg}"
PMAPORTS_DIR="${PMAPORTS_DIR:-$WORK_DIR/pmaports}"

# shellcheck source=../versions.env
source "$PORT_DIR/versions.env"

pmb() {
    if [ "${PMB_NO_COMPAT:-0}" = "1" ]; then
        pmbootstrap -c "$PMB_CONFIG" "$@"
    else
        python3 "$LIB_DIR/pmb-compat.py" -c "$PMB_CONFIG" "$@"
    fi
}

log()  { printf '[*] %s\n' "$*"; }
warn() { printf '[!] %s\n' "$*" >&2; }
die()  { printf '[x] %s\n' "$*" >&2; exit 1; }

find_tool() {
    local name="$1"
    local path
    if path="$(command -v "$name" 2>/dev/null)"; then
        printf '%s\n' "$path"
        return 0
    fi
    for path in "/usr/sbin/$name" "/sbin/$name" "/usr/local/sbin/$name" "/usr/bin/$name" "/bin/$name"; do
        if [ -x "$path" ]; then
            printf '%s\n' "$path"
            return 0
        fi
    done
    return 1
}

require_tool() {
    local name="$1"
    local pkg_hint="${2:-$name}"
    if ! find_tool "$name" >/dev/null; then
        die "Falta la herramienta requerida '$name'. Instala el paquete: $pkg_hint"
    fi
}

verify_sha512() {
    local file="$1"
    local expected="$2"
    local actual
    [ -f "$file" ] || die "No existe archivo para verificar SHA512: $file"
    actual="$(sha512sum "$file" | awk '{print $1}')"
    if [ "$actual" != "$expected" ]; then
        die "SHA512 inválido para $file
  esperado: $expected
  obtenido: $actual"
    fi
}

git_http11() {
    git -c http.version=HTTP/1.1 "$@"
}

fetch_file() {
    local url="$1"
    local dest="$2"
    local expected_sha512="${3:-}"

    mkdir -p "$(dirname "$dest")"
    if [ -f "$dest" ] && [ -n "$expected_sha512" ]; then
        local cur
        cur="$(sha512sum "$dest" | awk '{print $1}')"
        if [ "$cur" = "$expected_sha512" ]; then
            log "Usando caché verificada: $dest"
            return 0
        fi
        warn "Caché corrupta o desactualizada en $dest; descargando de nuevo..."
        rm -f "$dest"
    fi

    log "Descargando (HTTP/1.1) $url ..."
    local tmp="$dest.tmp"
    if find_tool curl >/dev/null; then
        if ! curl --http1.1 -fL --retry 3 --retry-delay 2 -o "$tmp" "$url"; then
            rm -f "$tmp"
            die "Falló la descarga de $url"
        fi
    elif find_tool wget >/dev/null; then
        if ! wget -O "$tmp" "$url"; then
            rm -f "$tmp"
            die "Falló la descarga de $url"
        fi
    else
        die "Se requiere curl o wget para descargar fuentes."
    fi
    mv "$tmp" "$dest"

    if [ -n "$expected_sha512" ]; then
        verify_sha512 "$dest" "$expected_sha512"
        log "SHA512 verificado correctamente para $(basename "$dest")."
    fi
}

version_ge() {
    # Returns 0 if $1 >= $2 (dot-separated numeric versions).
    local a="$1" b="$2"
    [ "$(printf '%s\n%s\n' "$b" "$a" | sort -V | head -n1)" = "$b" ]
}

nproc_safe() {
    if find_tool nproc >/dev/null; then
        nproc
    else
        getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1
    fi
}

ensure_line_in_file() {
    local pattern="$1"
    local line="$2"
    local file="$3"
    if ! grep -qF "$pattern" "$file"; then
        printf '%s\n' "$line" >> "$file"
    fi
}
