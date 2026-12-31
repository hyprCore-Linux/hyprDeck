#!/usr/bin/env bash
# Stage a hyprCore personalize overlay for hyprDeck, on top of an optional base.
# Usage:
#   merge-personalize-layers.sh <hyprcore_root> <hyprdeck_root> <dest> [base_personalize]
#
# base_personalize is any hyprCore personalize directory. Without one, dest holds
# only the hyprDeck layer and hyprCore supplies its defaults for everything else.
#
# hyprdeck_root is the hyprDeck checkout:
#   personalize/   branding, metadata, grub.d, and any other personalize drop-ins
#   configs/       optional home-config overrides, e.g. user-icon/face.jpg
set -euo pipefail

HYPRCORE_ROOT="${1:?usage: merge-personalize-layers.sh <hyprcore_root> <hyprdeck_root> <dest> [base_personalize]}"
OVERLAY_ROOT="${2:?}"
DEST="${3:?}"
BASE="${4:-}"

_info() { echo "merge-personalize-layers: $*"; }
_die() { echo "merge-personalize-layers: $*" >&2; exit 1; }

[[ -d "$HYPRCORE_ROOT/default" ]] || _die "missing hyprCore defaults: $HYPRCORE_ROOT/default"
[[ -z "$BASE" || -d "$BASE" ]] || _die "missing base personalize: $BASE"
[[ -d "$OVERLAY_ROOT" ]] || _die "missing hyprDeck root: $OVERLAY_ROOT"

HYPRCORE_ROOT="$(cd "$HYPRCORE_ROOT" && pwd)"
[[ -z "$BASE" ]] || BASE="$(cd "$BASE" && pwd)"
OVERLAY_ROOT="$(cd "$OVERLAY_ROOT" && pwd)"
mkdir -p "$DEST"
DEST="$(cd "$DEST" && pwd)"
# dest is wiped below, so it must never be the base itself.
[[ "$BASE" != "$DEST" ]] || _die "base and dest are the same directory: $DEST"

_copy_tree() {
	local src="$1" dest="$2"
	mkdir -p "$dest"
	if command -v rsync >/dev/null 2>&1; then
		rsync -a --delete --exclude '.git' "$src"/ "$dest"/
	else
		rm -rf "$dest"
		mkdir -p "$dest"
		cp -a "$src"/. "$dest"/
		rm -rf "$dest/.git"
	fi
}

_overlay_tree() {
	local src="$1" dest="$2"
	[[ -d "$src" ]] || return 0
	mkdir -p "$dest"
	if command -v rsync >/dev/null 2>&1; then
		rsync -a --exclude '.git' "$src"/ "$dest"/
	else
		cp -a "$src"/. "$dest"/
		rm -rf "$dest/.git"
	fi
}

_has_images() {
	local dir="$1" f
	[[ -d "$dir" ]] || return 1
	shopt -s nullglob
	for f in "$dir"/*.png "$dir"/*.jpg "$dir"/*.jpeg "$dir"/*.webp; do
		if [[ -f "$f" ]]; then
			shopt -u nullglob
			return 0
		fi
	done
	shopt -u nullglob
	return 1
}

# Replace KEY=value in dest, or append the overlay assignment.
_set_key() {
	local file="$1" key="$2" value="$3"
	local tmp
	tmp="$(mktemp)"
	if [[ -f "$file" ]] && grep -qE "^[[:space:]]*${key}=" "$file"; then
		awk -v key="$key" -v value="$value" '
			BEGIN { done=0 }
			$0 ~ "^[[:space:]]*" key "=" {
				if (!done) { print key "=" value; done=1 }
				next
			}
			{ print }
			END { if (!done) print key "=" value }
		' "$file" >"$tmp"
	else
		[[ -f "$file" ]] && cat "$file" >"$tmp"
		printf '%s=%s\n' "$key" "$value" >>"$tmp"
	fi
	mv "$tmp" "$file"
}

_overlay_assignments() {
	local src="$1" dest="$2"
	local line key value
	[[ -f "$src" ]] || return 0
	[[ -f "$dest" ]] || cp -a "$src" "$dest"
	while IFS= read -r line || [[ -n "$line" ]]; do
		[[ "$line" =~ ^[[:space:]]*# ]] && continue
		[[ "$line" =~ ^[[:space:]]*$ ]] && continue
		[[ "$line" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
		key="${BASH_REMATCH[1]}"
		value="${BASH_REMATCH[2]}"
		_set_key "$dest" "$key" "$value"
	done <"$src"
}

# hyprCore appends personalize/install-list onto the default list. A hyprDeck
# overlay must keep the base packages and add gaming extras, not replace the file.
_append_install_list() {
	local base_list="$1" extra_list="$2" dest_list="$3"
	local line pkg
	local -A seen=()

	if [[ -f "$base_list" ]]; then
		cp -a "$base_list" "$dest_list"
	else
		: >"$dest_list"
	fi

	while IFS= read -r line || [[ -n "$line" ]]; do
		[[ "$line" =~ ^[[:space:]]*# ]] && continue
		[[ "$line" =~ ^[[:space:]]*$ ]] && continue
		pkg="${line%%#*}"
		pkg="${pkg#"${pkg%%[![:space:]]*}"}"
		pkg="${pkg%"${pkg##*[![:space:]]}"}"
		[[ -n "$pkg" ]] && seen["$pkg"]=1
	done <"$dest_list"

	[[ -f "$extra_list" ]] || return 0
	{
		echo
		echo "# hyprDeck gaming extras — appended onto the base install-list"
		while IFS= read -r line || [[ -n "$line" ]]; do
			if [[ "$line" =~ ^[[:space:]]*# ]] || [[ "$line" =~ ^[[:space:]]*$ ]]; then
				printf '%s\n' "$line"
				continue
			fi
			pkg="${line%%#*}"
			pkg="${pkg#"${pkg%%[![:space:]]*}"}"
			pkg="${pkg%"${pkg##*[![:space:]]}"}"
			[[ -n "$pkg" ]] || continue
			[[ -n "${seen[$pkg]:-}" ]] && continue
			seen["$pkg"]=1
			printf '%s\n' "$line"
		done <"$extra_list"
	} >>"$dest_list"
}

_strip_nvidia() {
	local dest="$1"
	local lua="$dest/configs/hypr/hyprland.lua"
	local f

	rm -f "$dest/install/nvidia.sh"
	# Drop leftover NVIDIA blobs and module snippets if the base staged any.
	find "$dest" \( -iname 'NVIDIA-Linux-*.run' -o -iname '*nvidia*.run' \) -type f -delete 2>/dev/null || true
	find "$dest" \( -iname '*nvidia*' \) \( -path '*/modprobe.d/*' -o -name '*.conf' \) -type f -delete 2>/dev/null || true

	if [[ -f "$lua" ]]; then
		python3 - "$lua" <<'PY'
import pathlib, re, sys
path = pathlib.Path(sys.argv[1])
text = path.read_text()
text = re.sub(
    r"\n-- NVIDIA proprietary \(needed for Hyprland \+ RTX 4060\)\n"
    r".*?"
    r"\nend\n",
    "\n",
    text,
    count=1,
    flags=re.S,
)
path.write_text(text)
PY
	fi
	_info "stripped NVIDIA installer, env, and driver bits from dest"
}

_require_hyprdeck_gaming() {
	local lua="$1/configs/hypr/hyprland.lua"
	local stock="$HYPRCORE_ROOT/default/configs/hypr/hyprland.lua"
	# No hyprland.lua from the base: start from the hyprCore one, so the require
	# is there on the live ISO too.
	if [[ ! -f "$lua" ]]; then
		[[ -f "$stock" ]] || _die "missing $stock"
		mkdir -p "$(dirname "$lua")"
		cp -a "$stock" "$lua"
		_info "hyprland.lua ← hyprCore default"
	fi
	if grep -q 'require("hyprdeck-gaming")' "$lua"; then
		return 0
	fi
	printf '\n-- hyprDeck gaming defaults (VRR, tearing, Steam rules, on-screen keyboard)\nrequire("hyprdeck-gaming")\n' >>"$lua"
	_info "hyprland.lua += require(\"hyprdeck-gaming\")"
}

_stage_kernel_debs() {
	local dest="$1"
	local src="${HYPRDECK_KERNEL_DEB_DIR:-/var/tmp/hyprdeck-kernel}"
	local n=0 f
	[[ -d "$src" ]] || return 0
	mkdir -p "$dest/configs/hyprdeck/kernel"
	shopt -s nullglob
	for f in "$src"/linux-image-*.deb "$src"/linux-headers-*.deb; do
		[[ -f "$f" ]] || continue
		case "$f" in
			*-dbg_*) continue ;;
		esac
		cp -a "$f" "$dest/configs/hyprdeck/kernel/"
		n=$((n + 1))
	done
	shopt -u nullglob
	if ((n > 0)); then
		_info "kernel debs ← $src ($n packages)"
	fi
}

_info "base ${BASE:-none (hyprCore defaults)}"
_info "overlay $OVERLAY_ROOT"
_info "dest $DEST"

rm -rf "$DEST"
mkdir -p "$DEST"
[[ -z "$BASE" ]] || _copy_tree "$BASE" "$DEST"

_BASE_INSTALL_LIST=""
if [[ -f "$DEST/install-list" ]]; then
	_BASE_INSTALL_LIST="$(mktemp)"
	cp -a "$DEST/install-list" "$_BASE_INSTALL_LIST"
fi

# personalize/configs is often a symlink to the live configs tree. Resolve it
# from the base overlay, then materialize so hyprDeck can override files
# without writing into the base or ~/configs.
if [[ -n "$BASE" && -e "$BASE/configs" ]]; then
	_cfg_src="$(readlink -f "$BASE/configs")"
	rm -rf "$DEST/configs"
	mkdir -p "$DEST/configs"
	if [[ -d "$_cfg_src" ]]; then
		_copy_tree "$_cfg_src" "$DEST/configs"
	fi
fi

if [[ -d "$OVERLAY_ROOT/personalize" ]]; then
	_overlay_tree "$OVERLAY_ROOT/personalize" "$DEST"
fi

# Installed wallpapers are a whole set: hyprDeck images replace the base ones.
if _has_images "$OVERLAY_ROOT/personalize/images/installed"; then
	rm -rf "$DEST/images/installed"
	mkdir -p "$DEST/images/installed"
	_overlay_tree "$OVERLAY_ROOT/personalize/images/installed" "$DEST/images/installed"
	_info "images/installed ← hyprDeck"
fi

if [[ -d "$OVERLAY_ROOT/configs" ]]; then
	mkdir -p "$DEST/configs"
	_overlay_tree "$OVERLAY_ROOT/configs" "$DEST/configs"
	_info "configs ← hyprDeck/configs"
fi

# Keep the base metadata keys, then apply hyprDeck identity. Session id stays
# hyprcore-hyprland so LightDM and the wayland session file still match.
mkdir -p "$DEST/metadata"
if [[ -n "$BASE" && -f "$BASE/metadata/debian.env" ]]; then
	cp -a "$BASE/metadata/debian.env" "$DEST/metadata/debian.env"
fi
if [[ -n "$BASE" && -f "$BASE/metadata/debian.distro.conf" ]]; then
	cp -a "$BASE/metadata/debian.distro.conf" "$DEST/metadata/debian.distro.conf"
fi
_overlay_assignments "$OVERLAY_ROOT/personalize/metadata/debian.env" "$DEST/metadata/debian.env"
_overlay_assignments "$OVERLAY_ROOT/personalize/metadata/debian.distro.conf" "$DEST/metadata/debian.distro.conf"
if [[ -f "$DEST/metadata/debian.env" ]]; then
	_set_key "$DEST/metadata/debian.env" "HYPRCORE_DESKTOP_SESSION" "hyprcore-hyprland"
fi
if [[ -f "$DEST/metadata/debian.distro.conf" ]]; then
	_set_key "$DEST/metadata/debian.distro.conf" "HYPRCORE_DESKTOP_SESSION" "hyprcore-hyprland"
fi
_info "metadata ← base + hyprDeck (session hyprcore-hyprland)"

# GRUB drop-in clobbers the previous file. Keep the base settings
# and apply only the keys hyprDeck actually sets, usually GRUB_DISTRIBUTOR.
mkdir -p "$DEST/grub.d"
if [[ -n "$BASE" && -f "$BASE/grub.d/hyprcore-product.cfg" ]]; then
	cp -a "$BASE/grub.d/hyprcore-product.cfg" "$DEST/grub.d/hyprcore-product.cfg"
fi
_overlay_assignments "$OVERLAY_ROOT/personalize/grub.d/hyprcore-product.cfg" "$DEST/grub.d/hyprcore-product.cfg"
_info "grub.d ← base settings + hyprDeck keys"

if [[ -n "$_BASE_INSTALL_LIST" || -f "$OVERLAY_ROOT/personalize/install-list" ]]; then
	_append_install_list "${_BASE_INSTALL_LIST:-}" "$OVERLAY_ROOT/personalize/install-list" "$DEST/install-list"
	_info "install-list ← base + hyprDeck extras"
fi
[[ -n "$_BASE_INSTALL_LIST" ]] && rm -f "$_BASE_INSTALL_LIST"

_strip_nvidia "$DEST"
_require_hyprdeck_gaming "$DEST"
_stage_kernel_debs "$DEST"

_info "staged $DEST"
