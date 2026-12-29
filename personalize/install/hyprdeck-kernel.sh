#!/bin/sh
# Install the hyprDeck CachyOS-patched kernel beside Debian 7.3.10+deb14.
# hyprCore already installed the Debian kernel; this script keeps both and
# leaves GRUB defaulting to the newer custom kernel.
set -eu

log() {
	echo "[hyprdeck-kernel] $*"
}

find_deb_dir() {
	for d in \
		/etc/skel/configs/hyprdeck/kernel \
		/usr/share/hyprcore/hyprdeck-kernel \
		/var/tmp/hyprdeck-kernel
	do
		if ls "$d"/linux-image-*.deb >/dev/null 2>&1; then
			printf '%s\n' "$d"
			return 0
		fi
	done
	# User homes after Calamares copies skel.
	for d in /home/*/configs/hyprdeck/kernel /root/configs/hyprdeck/kernel; do
		if ls "$d"/linux-image-*.deb >/dev/null 2>&1; then
			printf '%s\n' "$d"
			return 0
		fi
	done
	return 1
}

cleanup_staged_debs() {
	rm -rf /etc/skel/configs/hyprdeck/kernel \
		/root/configs/hyprdeck/kernel
	for d in /home/*/configs/hyprdeck/kernel; do
		[ -d "$d" ] || continue
		rm -rf "$d"
	done
}

DEB_DIR="$(find_deb_dir || true)"
if [ -z "${DEB_DIR:-}" ]; then
	log "no hyprDeck kernel debs on this system; keeping Debian 7.3.10 only"
	exit 0
fi

log "installing kernel packages from $DEB_DIR"
# Keep Debian 7.3.10 as fallback; do not purge other kernels.
# Skip debug symbol packages if they were staged by accident.
set --
for deb in "$DEB_DIR"/linux-headers-*.deb "$DEB_DIR"/linux-image-*.deb; do
	[ -f "$deb" ] || continue
	case "$deb" in
		*-dbg_*) continue ;;
	esac
	set -- "$@" "$deb"
done
[ "$#" -gt 0 ] || {
	log "no image/headers debs in $DEB_DIR"
	exit 0
}
dpkg -i "$@" || apt-get install -y -f

if command -v update-grub >/dev/null 2>&1; then
	update-grub || true
elif command -v update-grub2 >/dev/null 2>&1; then
	update-grub2 || true
fi

cleanup_staged_debs
log "installed kernels:"
ls -1 /boot/vmlinuz-* 2>/dev/null | sed 's|.*/|  |' || true
log "OK"
