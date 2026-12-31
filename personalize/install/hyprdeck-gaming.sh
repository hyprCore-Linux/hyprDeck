#!/bin/sh
# hyprDeck Desktop: Steam on Hyprland, nested gamescope wrapper for stubborn titles.
# Staged to /usr/share/hyprcore/personalize-install/ and run by Calamares.
set -eu

log() {
	echo "[hyprdeck-gaming] $*"
}

ensure_i386() {
	if dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386; then
		return 0
	fi
	dpkg --add-architecture i386
	log "enabled foreign architecture i386"
}

install_gaming_packages() {
	export DEBIAN_FRONTEND=noninteractive
	ensure_i386
	apt-get update -qq
	# Desktop list uses --no-install-recommends; Steam still needs its 32-bit stack.
	apt-get install -y \
		steam-installer gamescope gamemode mangohud \
		mesa-vulkan-drivers mesa-vulkan-drivers:i386 \
		firmware-amd-graphics firmware-mediatek firmware-cirrus firmware-misc-nonfree \
		|| log "some gaming packages failed to install"
}

write_nested_wrapper() {
	install -d /usr/local/bin
	cat >/usr/local/bin/hyprdeck-gamescope <<'EOF'
#!/bin/sh
# Nested gamescope wrapper for stubborn Steam titles.
# Steam launch option: hyprdeck-gamescope -- %command%
set -eu
if [ "${1:-}" = "--" ]; then
	shift
fi
if [ "$#" -eq 0 ]; then
	echo "usage: hyprdeck-gamescope -- command [args...]" >&2
	exit 2
fi
exec gamescope -e -- "$@"
EOF
	chmod 0755 /usr/local/bin/hyprdeck-gamescope
	log "installed /usr/local/bin/hyprdeck-gamescope"
}

remove_gamescope_session() {
	# Older hyprDeck builds offered a LightDM gamescope Steam session.
	rm -f \
		/usr/share/wayland-sessions/hyprdeck-gamescope.desktop \
		/usr/local/bin/hyprdeck-gamescope-session \
		/usr/local/bin/hyprdeck-return-to-greeter \
		/etc/lightdm/lightdm.conf.d/99-hyprdeck-session-picker.conf
	log "Hyprland is the only login session; Steam runs on top of it"
}

ensure_hyprland_require() {
	for lua in \
		/etc/skel/configs/hypr/hyprland.lua \
		/etc/skel/.config/hypr/hyprland.lua
	do
		[ -f "$lua" ] || continue
		if grep -q 'require("hyprdeck-gaming")' "$lua"; then
			continue
		fi
		printf '\n-- hyprDeck gaming defaults (VRR, tearing, Steam rules)\nrequire("hyprdeck-gaming")\n' >>"$lua"
		log "added require(\"hyprdeck-gaming\") to $lua"
	done
}

install_gaming_packages
write_nested_wrapper
remove_gamescope_session
ensure_hyprland_require
log "OK"
