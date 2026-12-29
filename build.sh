#!/usr/bin/env bash
# Build a hyprDeck ISO: hyprCore, an optional base overlay, then hyprDeck on top.
#
#   ./build.sh                                  # hyprDeck directly on hyprCore
#   ./build.sh --base ../SomeDistro/personalize # hyprDeck on top of another overlay
#
# A full ISO build compiles the CachyOS-patched kernel debs when they are
# missing or older than this tree's kernel recipe. --lists-only skips that.
# A base is any hyprCore personalize directory. HYPRCORE_PERSONALIZE is used as
# the base when --base is not given. All other arguments go to hyprCore/build.sh.
set -euo pipefail

DECK_ROOT="$(cd "$(dirname "$0")" && pwd)"
HYPRCORE="$(cd "$DECK_ROOT/.." && pwd)/hyprCore"
MERGE="$DECK_ROOT/share/merge-personalize-layers.sh"
KERNEL="$DECK_ROOT/share/build-cachy-kernel.sh"
DEST="/var/tmp/hyprdeck-personalize-${USER}"

_die() { echo "hyprDeck: $*" >&2; exit 1; }

BASE="${HYPRCORE_PERSONALIZE:-}"
_lists_only=0
_rebuild_kernel=0
_args=()
while (($#)); do
	case "$1" in
		--base)
			[[ -n "${2:-}" ]] || _die "--base needs a personalize directory"
			BASE="$2"
			shift
			;;
		--base=*)
			BASE="${1#--base=}"
			[[ -n "$BASE" ]] || _die "--base needs a personalize directory"
			;;
		-h|--help|help)
			sed -n '2,/^set -/{/^#/s/^# \{0,1\}//p}' "$0"
			exit 0
			;;
		--lists-only|-l)
			_lists_only=1
			_args+=("$1")
			;;
		--rebuild-kernel)
			_rebuild_kernel=1
			;;
		*) _args+=("$1") ;;
	esac
	shift
done

[[ -f "$HYPRCORE/build.sh" ]] || _die "missing hyprCore build.sh at $HYPRCORE"
[[ -f "$MERGE" ]] || _die "missing $MERGE"
[[ -f "$KERNEL" ]] || _die "missing $KERNEL"
if [[ -n "$BASE" ]]; then
	[[ -d "$BASE" ]] || _die "missing base personalize at $BASE"
	[[ ! -d "$BASE/personalize" ]] || _die "$BASE is a project root; use --base $BASE/personalize"
fi

chmod +x "$MERGE" "$HYPRCORE/build.sh" "$KERNEL"

# Full ISO builds compile the custom kernel when needed, then stage the debs.
# --lists-only only regenerates package lists.
if [[ "$_lists_only" -eq 0 ]]; then
	_deb_dir="${HYPRDECK_KERNEL_DEB_DIR:-/var/tmp/hyprdeck-kernel}"
	if [[ "$_rebuild_kernel" -eq 1 ]]; then
		HYPRDECK_KERNEL_FORCE=1 "$KERNEL"
	else
		"$KERNEL"
	fi
	if ! ls "$_deb_dir"/linux-image-*.deb >/dev/null 2>&1; then
		_die "hyprDeck kernel debs missing in ${_deb_dir} after kernel build"
	fi
fi
"$MERGE" "$HYPRCORE" "$DECK_ROOT" "$DEST" "$BASE"

export HYPRCORE_PERSONALIZE="$DEST"
exec "$HYPRCORE/build.sh" "${_args[@]}"
