#!/bin/sh
# LightDM greeter setup: keep the hyprCore wallpaper, then watch for a keyboard.
set -eu

if [ -x /usr/local/sbin/hyprcore-lightdm-background.sh ]; then
	/usr/local/sbin/hyprcore-lightdm-background.sh || true
fi

if [ -x /usr/local/bin/hyprdeck-osk ]; then
	/usr/local/bin/hyprdeck-osk watch-greeter >/tmp/hyprdeck-osk-greeter.log 2>&1 &
fi

exit 0
