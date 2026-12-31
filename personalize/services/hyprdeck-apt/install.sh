#!/usr/bin/env bash
# Set up apt on the live ISO so Calamares can install steam-installer,
# gamescope and mesa-vulkan-drivers:i386 during the Desktop profile.
# gamescope stays available as a nested Steam launch wrapper, not a login session.
set -euo pipefail

NAME="${HYPRCORE_SERVICE_NAME:-hyprdeck-apt}"

# gamescope is not in trixie, and the sid build needs libraries that conflict
# with it. Backports has gamescope plus newer Mesa and firmware for these AMD
# devices. The i386 drivers must be the same version as the amd64 ones.
install -d /etc/apt/preferences.d
cat >/etc/apt/preferences.d/hyprdeck-backports <<'EOF'
Package: src:gamescope src:mesa src:mesa:any src:libdrm src:libdrm:any src:firmware-nonfree src:wlroots-0.18
Pin: release n=trixie-backports
Pin-Priority: 990
EOF
echo "[$NAME] graphics stack and firmware follow trixie-backports"

if dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386; then
	echo "[$NAME] i386 already enabled"
	exit 0
fi

dpkg --add-architecture i386
echo "[$NAME] enabled foreign architecture i386"
