# Local postmarketOS overlay for Motorola Moto E5 Play Go (motorola-pettyl).
# Based on pmaports linux-postmarketos-qcom-msm89x7; pkgrel is bumped above
# upstream so pmbootstrap prefers this local package.
# Note: scripts/setup-pmbootstrap.sh copies config, DTS and panel driver
# into the pmaports package directory next to this APKBUILD.
maintainer="Barnabas Czeman <barnabas.czeman@postmarketos.org>"
_flavor="postmarketos-qcom-msm89x7"
pkgname=linux-postmarketos-qcom-msm89x7
pkgver=7.1.3
pkgrel=9
pkgdesc="Mainline kernel fork for Qualcomm QM215/MSM8917/MSM8937/MSM8940/SDM429/SDM439 devices"
arch="aarch64"
_carch="arm64"
url="https://github.com/msm89x7-mainline/linux"
license="GPL-2.0-only"
options="!strip !check !tracedeps
	pmb:cross-native
	pmb:kconfigcheck-nftables
	pmb:kconfigcheck-uefi
"
makedepends="
	bison
	clang
	elfutils-dev
	findutils
	flex
	linux-headers
	lld
	llvm
	openssl-dev
	pahole
	perl
	postmarketos-installkernel
	python3
	zstd
"
_tag="$pkgver-r1"
_config="config-$_flavor.$arch"
source="
	$pkgname-v$_tag.tar.gz::$url/archive/v$_tag.tar.gz
	$_config
	msm8917-motorola-pettyl.dts
	panel-hlt-534-v0.c
"
builddir="$srcdir/linux-$_tag"

prepare() {
	default_prepare
	cp "$srcdir/config-$_flavor.$arch" .config

	# Add Motorola Moto E5 Play (pettyl) DTB (local port)
	cp "$srcdir/msm8917-motorola-pettyl.dts" \
		"$builddir/arch/arm64/boot/dts/qcom/msm8917-motorola-pettyl.dts"
	if ! grep -q msm8917-motorola-pettyl "$builddir/arch/arm64/boot/dts/qcom/Makefile"; then
		printf 'dtb-$(CONFIG_ARCH_QCOM)\t+= msm8917-motorola-pettyl.dtb\n' >> \
			"$builddir/arch/arm64/boot/dts/qcom/Makefile"
	fi

	# Add Motorola Moto E5 Play (pettyl) panel driver
	_panel_dir="$builddir/drivers/gpu/drm/panel/msm89x7-generated"
	if [ ! -d "$_panel_dir" ]; then
		error "Expected panel directory not found: $_panel_dir"
		return 1
	fi
	cp "$srcdir/panel-hlt-534-v0.c" "$_panel_dir/panel-hlt-534-v0.c"
	if ! grep -q "DRM_PANEL_HLT_534_V0" "$_panel_dir/Kconfig"; then
		if grep -q "^endmenu$" "$_panel_dir/Kconfig"; then
			sed -i '/^endmenu$/i\
config DRM_PANEL_HLT_534_V0\
	tristate "Motorola HLT 534 v0 panel"\
	default DRM_PANEL_MSM89X7_GENERATED\
' "$_panel_dir/Kconfig"
		else
			printf '\nconfig DRM_PANEL_HLT_534_V0\n\ttristate "Motorola HLT 534 v0 panel"\n\tdefault DRM_PANEL_MSM89X7_GENERATED\n' >> \
				"$_panel_dir/Kconfig"
		fi
	fi
	if ! grep -q "DRM_PANEL_HLT_534_V0" "$_panel_dir/Kconfig"; then
		error "Failed to register DRM_PANEL_HLT_534_V0 in $_panel_dir/Kconfig"
		return 1
	fi
	if ! grep -q "panel-hlt-534-v0.o" "$_panel_dir/Makefile"; then
		printf 'obj-$(CONFIG_DRM_PANEL_HLT_534_V0) += panel-hlt-534-v0.o\n' >> \
			"$_panel_dir/Makefile"
	fi
}

build() {
	unset LDFLAGS
	make ARCH="$_carch" LLVM=1 \
		KBUILD_BUILD_VERSION="$((pkgrel + 1 ))-postmarketOS"
}

package() {
	mkdir -p "$pkgdir"/boot
	make zinstall modules_install dtbs_install \
		ARCH="$_carch" \
		LLVM=1 \
		INSTALL_PATH="$pkgdir"/boot \
		INSTALL_MOD_PATH="$pkgdir"/usr \
		INSTALL_MOD_STRIP=1 \
		INSTALL_DTBS_PATH="$pkgdir"/boot/dtbs

	# ZBOOT EFI decompressor for EFI booting
	install -Dm644 "$builddir/arch/$_carch/boot/vmlinuz.efi" \
		"$pkgdir/boot/linux.efi"

	# Old GZIP'd kernel image for boot.img compatibility
	install -Dm644 "$builddir/arch/$_carch/boot/vmlinuz" \
		"$pkgdir/boot/vmlinuz"

	rm -f "$pkgdir"/usr/lib/modules/*/build "$pkgdir"/usr/lib/modules/*/source

	install -D "$builddir"/include/config/kernel.release \
		"$pkgdir"/usr/share/kernel/$_flavor/kernel.release
}

sha512sums="
c4bebf0d92f803297004d14573fbf0ccca5fc8927944f0aeecd767472ca21639ec931b6648b5601ec46eb49dd489939ae00e17f36933307bcdd371b87059796a  linux-postmarketos-qcom-msm89x7-v7.1.3-r1.tar.gz
f9c1cf967c7ea1086b44440fead5b5ba73d55bf94e35c229c9049eb4d367015acfba1f525db2b1ec4a007fae3332035761214e6a9218b215f4d40070e04c648b  config-postmarketos-qcom-msm89x7.aarch64
e21311472ab74dd6f1d473f2d3004f46161d2028aefcabd5eaae61c75fa3f52c380798a7893b3635a2dc2147be2662e449bcf4ca3379825fc1a1a8a9ccbca3da  msm8917-motorola-pettyl.dts
7e20f846a5294b70944ff3ee441e7ed3e5090c9ca8c4b3fab56d2af5db265c2214a5dfda77ca966f4db541463107028588216b08777f8345ce941632eecfd53f  panel-hlt-534-v0.c
"
