#!/usr/bin/env bash
# Stage the hyprDeck on-screen keyboard helpers onto the live ISO.
set -euo pipefail

NAME="${HYPRCORE_SERVICE_NAME:-hyprdeck-osk}"
SRC="$(cd "$(dirname "$0")" && pwd)"

install -d /usr/local/bin /usr/local/sbin /etc/lightdm/lightdm.conf.d
install -m 0755 "$SRC/hyprdeck-osk" /usr/local/bin/hyprdeck-osk
install -m 0755 "$SRC/hyprdeck-lightdm-setup.sh" /usr/local/sbin/hyprdeck-lightdm-setup.sh

cat >/etc/lightdm/lightdm.conf.d/21-hyprdeck-osk.conf <<'EOF'
# hyprDeck: keep the greeter wallpaper, then offer an on-screen keyboard
# when no physical keyboard is plugged in.
[Seat:*]
greeter-setup-script=/usr/local/sbin/hyprdeck-lightdm-setup.sh
EOF

echo "[$NAME] on-screen keyboard helpers installed"
