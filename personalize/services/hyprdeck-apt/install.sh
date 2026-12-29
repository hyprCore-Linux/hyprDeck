#!/usr/bin/env bash
# Enable i386 on the live ISO so Calamares can install steam-installer and
# mesa-vulkan-drivers:i386 during the Desktop profile.
set -euo pipefail

NAME="${HYPRCORE_SERVICE_NAME:-hyprdeck-apt}"

if dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386; then
	echo "[$NAME] i386 already enabled"
	exit 0
fi

dpkg --add-architecture i386
echo "[$NAME] enabled foreign architecture i386"
