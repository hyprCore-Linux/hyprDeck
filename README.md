# hyprDeck

hyprDeck is a handheld gaming layer for [hyprCore](https://github.com/hyprCore-Linux/hyprCore), a Debian 13 (trixie) and Hyprland live ISO builder. It adds Steam, a CachyOS-patched kernel, an on-screen keyboard, and its own branding.

It isn't a standalone distro and has no ISO builder of its own. You build it on top of either:

- **hyprCore directly**, for hyprCore plus the gaming layer, or
- **another hyprCore-based OS**, which keeps that OS's packages and configs and adds the gaming layer on top.

The hardware packages target AMD handhelds such as the Legion Go 2 and ROG Flow Z13.

## How the layers fit together

```text
  hyprDeck           this repo: gaming packages, kernel, branding
      ↓ over
  base (optional)    another OS's personalize/ directory
      ↓ over
  hyprCore           default/: stock desktop, installer, ISO builder
```

hyprCore reads its customizations from one *personalize* directory, which it lays over its own `default/` tree. Any OS built this way is a base hyprDeck can use.

`build.sh` does the following:

1. Builds the CachyOS-patched kernel packages if they are missing or out of date.
2. Copies the base, if there is one, to `/var/tmp/hyprdeck-personalize-$USER`.
3. Merges hyprDeck over that copy. The base itself is never modified.
4. Sets `HYPRCORE_PERSONALIZE` to the merged directory and runs `hyprCore/build.sh`.

With no base, hyprCore's defaults fill in everything hyprDeck doesn't set.

## Building

Clone hyprCore next to hyprDeck. The build looks for it at `../hyprCore`.

```bash
git clone https://github.com/hyprCore-Linux/hyprCore.git
git clone https://github.com/hyprCore-Linux/hyprDeck.git
cd hyprDeck
```

Then build the ISO. A full build compiles the CachyOS-patched kernel first when the packages in `/var/tmp/hyprdeck-kernel` are missing or no longer match this tree's kernel recipe:

```bash
# On hyprCore directly
./build.sh

# On top of another hyprCore-based OS
./build.sh --base ../OtherOS/personalize
```

The kernel build starts from a Debian kernel config in `/boot`. If its default isn't on your machine, set `HYPRDECK_DEBIAN_CONFIG` to one that is. The finished ISO is saved as `~/hyprdeck.iso`. live-build needs `sudo`.

### Options

| Option | Effect |
|--------|--------|
| `--base DIR` | Build on top of this personalize directory |
| `--lists-only` | Generate the package lists and stop. Doesn't build the kernel packages |
| `--clean` | Also delete the apt package cache before building |
| `--rebuild-kernel` | Rebuild the kernel packages even if current ones are already present |
| `--help` | Show usage |

| Variable | Effect |
|----------|--------|
| `HYPRCORE_PERSONALIZE` | Used as the base when `--base` isn't given |
| `HYPRDECK_KERNEL_DEB_DIR` | Where the kernel packages are kept (default `/var/tmp/hyprdeck-kernel`) |
| `HYPRDECK_DEBIAN_CONFIG` | Debian kernel config used for the CachyOS-patched build |

## Using another OS as the base

Point `--base` at the OS's `personalize` directory, not its project root. Every part of it is optional, and the layout is described in hyprCore's [`personalize.example/`](https://github.com/hyprCore-Linux/hyprCore/tree/master/personalize.example).

If you customize hyprCore through its own `personalize/` directory, hyprDeck doesn't pick that up automatically. Pass it with `--base ../hyprCore/personalize`.

When both layers provide something, they combine like this:

| Content | Result |
|---------|--------|
| `install-list` | Base packages are kept and hyprDeck's are added |
| `metadata/`, `grub.d/hyprcore-product.cfg` | hyprDeck's values win. Other base settings are kept |
| `images/installed/` | hyprDeck's wallpapers replace the base's whole set |
| `configs/hypr/hyprland.lua` | The base's file is kept, with a line added to load `hyprdeck-gaming.lua` |
| Everything else | Merged file by file. hyprDeck wins when both have the same file |

NVIDIA install scripts, drivers, and settings from the base are removed, because hyprDeck targets AMD graphics.

> **Check the base for private files before sharing an ISO.** Everything in its `personalize` directory is copied into the build, including the target of a symlinked `configs/`. SSH keys or other secrets in there can end up on the ISO.

## What hyprDeck adds

The on-screen keyboard ships on the live ISO. The rest apply to the installer's **Desktop** profile:

- **Gaming packages:** Steam, gamescope, GameMode, MangoHud, and 64-bit and 32-bit AMD Vulkan drivers.
- **Handheld firmware:** AMD graphics, MediaTek Wi-Fi and Bluetooth, and Cirrus Logic speaker amplifiers.
- **Kernel:** a CachyOS-patched build for x86-64-v3 CPUs, installed beside Debian's kernel so you can still boot that one.
- **Hyprland session:** LightDM signs in to Hyprland only. Steam runs as a normal window on that desktop.
- **On-screen keyboard:** if no physical keyboard is plugged in, LightDM and Hyprland show a virtual keyboard when a text field is focused.
- **Hyprland game rules:** variable refresh rate in fullscreen, tearing for games, and no idle timeout while playing fullscreen.
- **`hyprdeck-gamescope`:** runs a single game inside gamescope. Use it as a Steam launch option: `hyprdeck-gamescope -- %command%`.

## Repository layout

| Path | Contents |
|------|----------|
| `build.sh` | Builds the kernel if needed, merges the layers, and starts the hyprCore build |
| `share/merge-personalize-layers.sh` | The merge rules |
| `share/build-cachy-kernel.sh` | Builds the kernel packages. `build.sh` runs this automatically |
| `personalize/` | Packages, install scripts, branding, metadata, and GRUB settings |
| `configs/` | Hyprland game rules and the default user picture |
