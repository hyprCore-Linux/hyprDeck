#!/bin/sh
# hyprDeck Desktop: nested gamescope wrapper, Steam gamescope session, LightDM picker.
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

write_return_to_greeter() {
	install -d /usr/local/bin
	cat >/usr/local/bin/hyprdeck-return-to-greeter <<'EOF'
#!/bin/sh
# Leave the gamescope Steam session and return to the LightDM greeter.
set -eu
pkill -TERM -x steam 2>/dev/null || true
pkill -TERM -x steamwebhelper 2>/dev/null || true
pkill -TERM -x gamescope 2>/dev/null || true
sleep 1
pkill -KILL -x steam 2>/dev/null || true
pkill -KILL -x gamescope 2>/dev/null || true
# End the login session so LightDM shows the greeter again.
if command -v loginctl >/dev/null 2>&1 && [ -n "${XDG_SESSION_ID:-}" ]; then
	loginctl terminate-session "$XDG_SESSION_ID" 2>/dev/null || true
fi
exit 0
EOF
	chmod 0755 /usr/local/bin/hyprdeck-return-to-greeter
}

write_gamescope_session() {
	install -d /usr/local/bin /usr/share/wayland-sessions
	cat >/usr/local/bin/hyprdeck-gamescope-session <<'EOF'
#!/bin/sh
# LightDM gamescope Steam session. Exiting Steam returns to the greeter.
set -eu

export XDG_SESSION_TYPE=wayland
export XDG_CURRENT_DESKTOP=gamescope
export STEAM_GAMEPADUI=1

_steam=""
for _c in /usr/games/steam /usr/bin/steam /usr/local/bin/steam; do
	if [ -x "$_c" ]; then
		_steam="$_c"
		break
	fi
done
if [ -z "$_steam" ]; then
	echo "hyprdeck-gamescope-session: steam is not installed" >&2
	exit 1
fi

# If Steam exits, gamescope exits, and LightDM returns to the greeter.
exec gamescope -e -- "$_steam" -gamepadui
EOF
	chmod 0755 /usr/local/bin/hyprdeck-gamescope-session

	cat >/usr/share/wayland-sessions/hyprdeck-gamescope.desktop <<'EOF'
[Desktop Entry]
Name=hyprDeck (Steam)
Comment=Steam Big Picture in gamescope
Exec=/usr/local/bin/hyprdeck-gamescope-session
TryExec=/usr/local/bin/hyprdeck-gamescope-session
Type=Application
DesktopNames=gamescope
EOF
	chmod 0644 /usr/share/wayland-sessions/hyprdeck-gamescope.desktop
	log "installed gamescope Steam session"
}

configure_lightdm_picker() {
	install -d /etc/lightdm/lightdm.conf.d
	# Installed greeter: no autologin, session chooser visible, do not pin Hyprland.
	# Live ISO keeps 50-hyprcore-live-autologin.conf on Hyprland.
	cat >/etc/lightdm/lightdm.conf.d/98-hyprcore-autologin.conf <<'EOF'
# hyprDeck installed greeter. No autologin. Session picker lists Hyprland and Steam.
[Seat:*]
# user-session left unset so LightDM can offer hyprcore-hyprland and hyprdeck-gamescope
EOF
	# Keep Hyprland as the default selection without hiding the chooser.
	cat >/etc/lightdm/lightdm.conf.d/99-hyprdeck-session-picker.conf <<'EOF'
[Seat:*]
user-session=hyprcore-hyprland
EOF
	log "LightDM session picker enabled (Hyprland default, Steam available)"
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
write_return_to_greeter
write_gamescope_session
configure_lightdm_picker
ensure_hyprland_require
log "OK"
