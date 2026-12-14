# Fedora Hyprland & Quickshell Dotfiles (End-4 / Illogical Impulse)

Working dotfiles for **Hyprland 0.57+ (native Lua config)** with the **end-4 `ii` quickshell desktop shell** — bar, sidebars, overview, notification popups, screen corners, the works.

Originally built for **Fedora Linux**, also verified on **Debian 13 / Parrot Security 7.5** (with the Nix quickshell, see below).

## What's inside

| Path | Contents |
|---|---|
| `hypr/` | Complete Hyprland config in **native Lua** — `hyprland.lua` entry point, modular `hyprland/` + `custom/` sources, keybinds, window rules, animations, scripts |
| `quickshell/ii/` | The full end-4 `ii` shell config (bar, sidebars, overview, notifications, services) |
| `install.sh` | Dependency install, config deploy, and the post-install fixes below |

## Features

- **Hyprland 0.57+ native Lua config** — no `hyprlang` `.conf` files, entry point is `hyprland.lua`.
- **Quickshell `ii` bar** (`qs -c ii`) with all submodules, including `rounded-polygon-qmljs`.
- **Smooth window drag & drop** — `Super + LMB` move, `Super + RMB` resize.
- **Touchpad gestures** — 3/4-finger horizontal workspace swipe.
- **Fluid animations** — `slidefade` workspace transitions tuned with `menu_decel`.
- **Multi-monitor** support in Hyprland and the quickshell overview.
- **Notification popups** owned by quickshell (mako is disabled — see fixes).

## Requirements

- Hyprland **0.57+** (Lua config API: `hl.config`, `hl.bind`, `hl.exec_cmd`)
- quickshell (see version note below)
- `wl-clipboard`, `cliphist`, `grim`, `slurp`, `jq`, `python3`
- Recommended: `hypridle`, `hyprlock`, `swww`, `fuzzel`, `matugen`, `brightnessctl`, `playerctl`, `kde-material-you-colors`

## Install

```bash
git clone https://github.com/aarushlohit/fedora-hyprland-dots.git
cd fedora-hyprland-dots
./install.sh              # deps + deploy + fixes + restart shell
```

Other modes:

```bash
./install.sh --config      # deploy config only (no packages, no fixes)
./install.sh --fixes       # re-apply the post-install fixes only
./install.sh --no-start    # deploy but don't reload/restart the shell
```

Existing `~/.config/hypr` and `~/.config/quickshell/ii` are backed up to
`*.bak.<timestamp>` before being replaced. Safe to re-run.

Then log out and back in (or `hyprctl reload`), and the bar starts via
`hyprland/execs.lua` (`qs -c ii`).

## The three fixes (what `install.sh` applies)

Fresh installs fail in three non-obvious ways — the script fixes all of them:

1. **PATH** — `custom/env.lua` prepends `~/.nix-profile/bin` so the Nix `qs`/
   `cliphist` wrappers resolve when Hyprland spawns processes. Harmless if
   nix isn't installed (nonexistent PATH entries are skipped).
2. **Fonts** — links home-manager's fontconfig snippets into
   `~/.config/fontconfig/conf.d/` so **Material Symbols Rounded** (the bar
   icons) is visible to fontconfig. Without this, the bar shows tofu boxes.
3. **Notifications** — `systemctl --user disable --now mako.service`. Exactly
   one daemon may own `org.freedesktop.Notifications`; mako is dbus-activated
   and would steal it from quickshell, silently killing notification popups.

## quickshell version note

This config needs the quickshell that end-4 pins (≈ **0.2.1**).

- **Fedora**: `sudo dnf install quickshell` works.
- **Debian / Parrot**: the packaged `/usr/bin/qs` (0.3.0) **cannot load this
  config**. Use the Nix build:

  ```bash
  # nix + home-manager path used on Parrot/Debian:
  # (end-4's experimental installer: sdata/dist-nix in end-4/dots-hyprland)
  nix profile install github:end-4/dots-hyprland?dir=sdata/dist-nix
  ```

  or otherwise ensure `~/.nix-profile/bin/qs` precedes `/usr/bin` in `PATH`
  (fix #1 above already does this).

## Verify it works

```bash
# bar present?
hyprctl layers | grep quickshell

# notifications work?
gdbus call --session --dest org.freedesktop.Notifications \
  --object-path /org/freedesktop/Notifications \
  --method org.freedesktop.Notifications.Notify test 0 "" hello world "[]" "{}" 10000

# fonts?
fc-match "Material Symbols Rounded"

# config errors?
hyprctl configerrors
```

## Keybinds

Reference: `hypr/hyprland/keybinds.lua` (Super = Mod4). Common ones:
`Super + LMB` drag, `Super + RMB` resize, `Super + Space` overview,
`Super + V` clipboard history, `Super + Alt + L` lock (needs `hyprlock`).

## Uninstall / rollback

```bash
ls ~/.config/*.bak.*        # timestamps from install.sh
mv ~/.config/hypr.bak.<ts> ~/.config/hypr
mv ~/.config/quickshell/ii.bak.<ts> ~/.config/quickshell/ii
systemctl --user enable --now mako.service   # if you want mako back
```
