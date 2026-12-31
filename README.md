# motorola-pettyl postmarketOS port

Port vibecodeado de **postmarketOS** (ahora **Nura**) para el **Motorola Moto E5 Play Go** (`pettyl`).

## Estructura del repositorio

```text
pettyl_pmos_port/
├── APKBUILD                                      # Overlay local de linux-postmarketos-qcom-msm89x7 (7.1.3-r9)
├── config-postmarketos-qcom-msm89x7.aarch64      # Configuración del kernel (CONFIG_DRM_PANEL_HLT_534_V0=m)
├── versions.env                                  # Versiones fijadas (kernel, lk2nd, pmaports)
├── patches/pmaports/
│   └── 0001-crossdirect-set-argv0-for-qemu-fallback.patch
├── device/motorola-pettyl/
│   ├── APKBUILD                                  # Paquete device-motorola-pettyl
│   ├── deviceinfo                                # Metadatos, offsets de boot.img y particiones fastboot
│   ├── msm8917-motorola-pettyl.dts               # Device Tree del kernel
│   ├── panel-hlt-534-v0.c                        # Driver DRM MIPI DSI del panel hlt,534-v0 (480x960)
│   └── panel-hlt-534-v0.dtsi                     # Referencia generada (no se compila directamente)
├── lk2nd/device/dts/msm8952/
│   ├── msm8917-motorola-pettyl.dts               # Device Tree para lk2nd
│   └── rules.mk                                  # Referencia (build-lk2nd.sh parchea el upstream)
└── scripts/
    ├── lib.sh                                    # Utilidades compartidas (logs, SHA512, descarga, PATH)
    ├── check-deps.sh                             # Verificación de dependencias por modo
    ├── setup-pmbootstrap.sh                      # Configura pmbootstrap, pmaports, overlay y chroot
    ├── build-pmos.sh                             # Compila paquetes e imagen con pmbootstrap y exporta a dist/pmos/
    ├── build-kernel.sh                           # Compila kernel standalone (Image.gz, módulos, DTBs)
    ├── build-lk2nd.sh                            # Clona lk2nd fijado, añade DTS y compila lk2nd.img
    ├── build-system.sh                           # Prepara dist/out-test/userdata-sparse.img (convierte o reutiliza sparse)
    ├── build-all.sh                              # Orquestador (--mode pmos|standalone|all)
    └── flash-fastboot.sh                         # Flasheo seguro opcional por fastboot en lk2nd
```

## Versiones fijadas

Definidas centralmente en [`versions.env`](versions.env) (sobrescribibles por variables de entorno):

- **Kernel**: `msm89x7-mainline/linux` tag `v7.1.3-r1` (SHA512 verificado)
- **Paquete kernel**: `linux-postmarketos-qcom-msm89x7` `7.1.3-r9` (overlay local limpio: DTS de pettyl + panel hlt,534-v0, sin parches drm/msm ni hacks de Adreno)
- **Mesa**: paquetes oficiales de Alpine/postmarketOS (sin override local)
- **Firmware GPU**: `linux-firmware-qcom` oficial (Adreno a300), sin binarios a300 sueltos en el paquete del dispositivo
- **lk2nd**: `msm8916-mainline/lk2nd` tag `23.1`, target `lk2nd-msm8952`
- **pmaports**: canal `edge`, fijado por defecto al commit `367f5ee02dfde89d81054a96ea375b2eb4fb0a8f` (sobrescribible con `PMAPORTS_REF=<sha>`); incluye el parche local de `crossdirect`
- **pmbootstrap**: `>= 3.0.0`

## Dependencias del host

En Debian/Ubuntu:

```bash
sudo apt install \
  git curl coreutils tar gzip zstd \
  build-essential clang lld llvm bison flex bc perl python3 \
  device-tree-compiler dwarves \
  gcc-arm-none-eabi \
  e2fsprogs android-sdk-libsparse-utils fastboot
```

Y `pmbootstrap` (`>= 3.0.0`), por ejemplo vía paquete de la distro o `pipx install pmbootstrap`.

Comprueba todas las dependencias antes de compilar:

```bash
./scripts/check-deps.sh all
```

## Flujo de compilación

### 1. Flujo completo recomendado (postmarketOS con `pmbootstrap`)

Prepara `pmbootstrap`, `pmaports`, el overlay de `motorola-pettyl` (kernel limpio + DTS/panel) y el chroot; compila kernel y `device-motorola-pettyl`; genera `boot.img` y rootfs; compila `lk2nd`; y empaqueta `userdata-sparse.img` (UI por defecto: Phosh):

```bash
./scripts/build-all.sh --mode pmos
```

Equivalente paso a paso:

```bash
./scripts/setup-pmbootstrap.sh
./scripts/build-pmos.sh
./scripts/build-lk2nd.sh
./scripts/build-system.sh
```

### Artefactos generados

```text
dist/
├── boot/
│   ├── vmlinuz                  # Kernel comprimido (standalone)
│   ├── vmlinuz-dtb              # Kernel + DTB concatenado
│   ├── vmlinuz.efi              # Imagen EFI si aplica
│   ├── kernel.config            # .config resultante de olddefconfig
│   └── dtbs/msm8917-motorola-pettyl.dtb
├── modules/                     # Módulos instalados (standalone)
├── lk2nd/
│   ├── lk2nd.img                # Bootloader secundario lk2nd-msm8952
│   └── msm8917-motorola-pettyl.dtb
├── pmos/                        # Exportado por pmbootstrap (boot.img, rootfs, etc.)
└── out-test/
    └── userdata-sparse.img      # Imagen sparse para `fastboot flash userdata`
```

## Flasheo por fastboot (en `lk2nd`)

El script [`scripts/flash-fastboot.sh`](scripts/flash-fastboot.sh) no asume que el teléfono esté conectado y solicita confirmación antes de escribir particiones:

```bash
# Verificar detección de lk2nd y variables fastboot
./scripts/flash-fastboot.sh info

# Simular comandos sin tocar el dispositivo
./scripts/flash-fastboot.sh --dry-run all

# Flashear boot.img y userdata-sparse.img (desde fastboot DE lk2nd)
./scripts/flash-fastboot.sh boot
./scripts/flash-fastboot.sh rootfs
# o ambos:
./scripts/flash-fastboot.sh all
```

## Acceso SSH y seguridad

- Cuando postmarketOS arranque con USB networking activo, la IP habitual es `172.16.42.1` (`ssh <usuario>@172.16.42.1`). Usuario suele ser "user"

## Estado

### Que anda?

* Wi-Fi (probado con workarounds, a revisar)
* Bluetooth
* Batería
* GPU Adreno 308 (tenía problemas. En el último fix intenté que se arreglara, pero no pude probarlo, ya que mi celular murió antes de probar. Queda pendiente)
* Touchscreen

### Que falla?

* Modem (todo: llamadas, datos, y sms)
* Altavoz
* Cámara

### Sin testear

* Tarjeta SD
* Acelerometro
* Magnetometro
* Luz ambiental
* Háptica
* GPS
* NFC (creo que este modelo no lo tiene)
