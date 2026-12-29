#!/usr/bin/env bash
# Build hyprDeck CachyOS-patched Linux 7.4 kernel debs for x86-64-v3.
# Output stays under /var/tmp; nothing is written into the git checkout.
# hyprDeck/build.sh runs this automatically. Existing debs are reused when
# they match this recipe, unless HYPRDECK_KERNEL_FORCE=1.
#
#   share/build-cachy-kernel.sh
#   HYPRDECK_KERNEL_DEB_DIR=/var/tmp/hyprdeck-kernel share/build-cachy-kernel.sh
set -euo pipefail

KERNEL_VER="${HYPRDECK_KERNEL_VER:-7.4.0}"
CACHY_TAG="${HYPRDECK_CACHY_TAG:-cachyos-7.4.0-5}"
LOCALVERSION="${HYPRDECK_KERNEL_LOCALVERSION:--hyprdeck}"
DEB_DIR="${HYPRDECK_KERNEL_DEB_DIR:-/var/tmp/hyprdeck-kernel}"
WORK="${HYPRDECK_KERNEL_WORK:-/var/tmp/hyprdeck-kernel-build}"
JOBS="${HYPRDECK_KERNEL_JOBS:-$(nproc)}"
PATCH_BASE="https://raw.githubusercontent.com/CachyOS/kernel-patches/master/7.4"
CACHY_URL="https://github.com/CachyOS/linux/releases/download/${CACHY_TAG}/${CACHY_TAG}.tar.gz"
VANILLA_URL="https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-${KERNEL_VER}.tar.xz"
DEBIAN_CONFIG="${HYPRDECK_DEBIAN_CONFIG:-/boot/config-7.3.10+deb14-amd64}"
STAMP="$DEB_DIR/recipe"

_info() { echo "build-cachy-kernel: $*"; }
_die() { echo "build-cachy-kernel: $*" >&2; exit 1; }

need_cmd() {
	command -v "$1" >/dev/null 2>&1 || _die "missing command: $1"
}

_recipe() {
	printf '%s\n' \
		"KERNEL_VER=$KERNEL_VER" \
		"CACHY_TAG=$CACHY_TAG" \
		"LOCALVERSION=$LOCALVERSION" \
		"DEBIAN_CONFIG=$DEBIAN_CONFIG"
}

_have_debs() {
	ls "$DEB_DIR"/linux-image-*.deb >/dev/null 2>&1 \
		&& ls "$DEB_DIR"/linux-headers-*.deb >/dev/null 2>&1
}

mkdir -p "$DEB_DIR"
if [[ "${HYPRDECK_KERNEL_FORCE:-0}" != 1 ]] && _have_debs && [[ -f "$STAMP" ]] \
	&& cmp -s <(_recipe) "$STAMP"; then
	_info "reusing kernel debs in $DEB_DIR"
	ls -lh "$DEB_DIR"/linux-image-*.deb "$DEB_DIR"/linux-headers-*.deb
	exit 0
fi

need_cmd curl
need_cmd make
need_cmd gcc
need_cmd python3
need_cmd bc
need_cmd bison
need_cmd flex
need_cmd openssl
need_cmd pahole
need_cmd rsync
need_cmd dpkg-buildpackage

mkdir -p "$WORK"
cd "$WORK"

if [[ ! -f "${CACHY_TAG}.tar.gz" ]]; then
	_info "downloading ${CACHY_TAG}"
	curl -fL --retry 3 -o "${CACHY_TAG}.tar.gz" "$CACHY_URL"
fi

SRC="$WORK/${CACHY_TAG}"
if [[ ! -d "$SRC" ]]; then
	_info "extracting ${CACHY_TAG}"
	tar -xf "${CACHY_TAG}.tar.gz"
	# Tarball may unpack as linux-* or the tag name.
	if [[ ! -d "$SRC" ]]; then
		_found="$(find "$WORK" -mindepth 1 -maxdepth 1 -type d -name 'cachyos-*' -o -name 'linux-*' | head -n 1)"
		[[ -n "$_found" ]] || _die "could not find extracted kernel tree"
		SRC="$_found"
	fi
fi

cd "$SRC"

# Handheld quirks for Legion Go / ROG devices. Skip if already present.
if [[ ! -f "$WORK/0001-handheld.patch" ]]; then
	_info "downloading CachyOS handheld patch"
	curl -fL --retry 3 -o "$WORK/0001-handheld.patch" "$PATCH_BASE/misc/0001-handheld.patch"
fi
if patch -p1 --dry-run <"$WORK/0001-handheld.patch" >/dev/null 2>&1; then
	_info "applying handheld patch"
	patch -p1 <"$WORK/0001-handheld.patch"
else
	_info "handheld patch did not apply cleanly; continuing with the CachyOS tree"
fi

[[ -f "$DEBIAN_CONFIG" ]] || _die "missing Debian kernel config: $DEBIAN_CONFIG"
cp -a "$DEBIAN_CONFIG" .config

# Debian config points at distro certs that are not in this tree.
./scripts/config --set-str SYSTEM_TRUSTED_KEYS ""
./scripts/config --set-str SYSTEM_REVOCATION_KEYS ""
./scripts/config --set-str MODULE_SIG_KEY "certs/signing_key.pem"

# x86-64-v3, not native. Keep EEVDF (do not enable BORE/BMQ).
if grep -q 'config X86_64_VERSION' arch/x86/Kconfig* 2>/dev/null \
	|| grep -q 'X86_64_VERSION' arch/x86/Kconfig; then
	./scripts/config -d X86_NATIVE_CPU -e GENERIC_CPU --set-val X86_64_VERSION 3 || true
fi
if grep -q 'config GENERIC_CPU3' arch/x86/Kconfig; then
	./scripts/config -d X86_NATIVE_CPU -e GENERIC_CPU3 || true
fi
./scripts/config -d SCHED_BORE -d SCHED_ALT -d SCHED_BMQ || true
# Debian .config enables Rust with a distro rustc pin. Build with GCC only.
./scripts/config -d RUST || true

_info "olddefconfig"
make olddefconfig

_info "building debs with ${JOBS} jobs (EEVDF, x86-64-v3, ${LOCALVERSION})"
make -j"$JOBS" bindeb-pkg \
	LOCALVERSION="$LOCALVERSION" \
	KDEB_PKGVERSION="${KERNEL_VER}-1hyprdeck" \
	KDEB_SOURCENAME="linux-hyprdeck"

shopt -s nullglob
debs=()
for f in "$WORK"/linux-image-*"${LOCALVERSION}"*_amd64.deb "$WORK"/linux-headers-*"${LOCALVERSION}"*_amd64.deb; do
	case "$f" in
		*-dbg_*) continue ;;
	esac
	debs+=("$f")
done
shopt -u nullglob
((${#debs[@]} > 0)) || _die "kernel build produced no image/headers debs in $WORK"

rm -f "$DEB_DIR"/linux-image-*.deb "$DEB_DIR"/linux-headers-*.deb
cp -a "${debs[@]}" "$DEB_DIR/"
_recipe >"$STAMP"
_info "wrote:"
ls -lh "$DEB_DIR"/linux-image-*.deb "$DEB_DIR"/linux-headers-*.deb
