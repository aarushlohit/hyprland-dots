#!/usr/bin/env bash
# install.sh — deploy these dotfiles to ~/.config and apply the fixes that
# make the ii (illogical-impulse) quickshell bar work on Hyprland 0.57+ (lua).
#
# Usage:
#   ./install.sh           # install deps + deploy config + apply fixes
#   ./install.sh --config  # deploy config only (skip package installation)
#   ./install.sh --fixes   # apply the post-install fixes only
#   ./install.sh --no-start # deploy but don't reload/restart the shell
#
# Safe to re-run: existing ~/.config/hypr and ~/.config/quickshell are backed
# up to ~/.config/<name>.bak.<timestamp> before being replaced.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_SUFFIX="$(date +%Y%m%d-%H%M%S)"
DO_DEPS=1
DO_CONFIG=1
DO_FIXES=1
DO_START=1

for arg in "$@"; do
    case "$arg" in
        --config) DO_DEPS=0; DO_FIXES=0 ;;
        --fixes)  DO_DEPS=0; DO_CONFIG=0 ;;
        --deps)   DO_CONFIG=0; DO_FIXES=0 ;;
        --no-start) DO_START=0 ;;
        -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $arg (see --help)" >&2; exit 1 ;;
    esac
done

info()  { printf '\033[34m[.]\033[0m %s\n' "$*"; }
ok()    { printf '\033[32m[+]\033[0m %s\n' "$*"; }
warn()  { printf '\033[33m[!]\033[0m %s\n' "$*"; }
die()   { printf '\033[31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------- distro ----
PKG_MGR=""
if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    case "${ID:-}" in
        debian|parrot|ubuntu|pop|linuxmint) PKG_MGR=apt ;;
        fedora|rhel|centos)                 PKG_MGR=dnf ;;
        arch|manjaro|endeavouros)           PKG_MGR=pacman ;;
        nixos)                              PKG_MGR=nix ;;
    esac
fi

# ------------------------------------------------------------- 1. deps ------
install_deps() {
    [ "$DO_DEPS" -eq 1 ] || return 0
    [ -n "$PKG_MGR" ] || { warn "unknown distro — skipping dependency install"; return 0; }

    # Required for the bar + core desktop
    local required=( hyprland quickshell wl-clipboard cliphist grim slurp jq python3 )
    # Strongly recommended (missing pieces degrade features, not the bar)
    local recommended=( hypridle hyprlock swww fuzzel matugen brightnessctl playerctl \
                        network-manager-applet power-profiles-daemon libnotify \
                        qt6-wayland kvantum-theme-material2 ttf-material-symbols-rounded )

    info "installing dependencies with $PKG_MGR (recommended packages may be skipped by the PM)"
    case "$PKG_MGR" in
        apt)
            sudo apt-get update
            sudo apt-get install -y "${required[@]}" || die "required packages failed to install"
            sudo apt-get install -y "${recommended[@]}" || warn "some recommended packages unavailable — continuing"
            # Debian's packaged quickshell is too old for this config.
            if quickshell --version 2>/dev/null | grep -q '0\.3'; then
                warn "Debian's quickshell 0.3.x cannot load this config."
                warn "Use the Nix build instead (see README 'Nix quickshell' section)."
            fi
            ;;
        dnf)
            sudo dnf install -y "${required[@]}" || die "required packages failed to install"
            sudo dnf install -y "${recommended[@]}" || warn "some recommended packages unavailable — continuing"
            ;;
        pacman)
            sudo pacman -Sy --noconfirm "${required[@]}" || die "required packages failed to install"
            sudo pacman -S --noconfirm "${recommended[@]}" || warn "some recommended packages unavailable — continuing"
            ;;
        nix)
            warn "NixOS: add these packages to environment.systemPackages / home.packages instead:"
            printf '    %s\n' "${required[@]}"
            ;;
    esac
    ok "dependencies installed"
}

# ----------------------------------------------------------- 2. deploy ------
backup_and_copy() {
    local src="$1" dst="$2"
    if [ -e "$dst" ]; then
        mv "$dst" "${dst}.bak.${BACKUP_SUFFIX}"
        info "backed up $dst -> ${dst}.bak.${BACKUP_SUFFIX}"
    fi
    mkdir -p "$(dirname "$dst")"
    cp -r "$src" "$dst"
}

deploy_config() {
    [ "$DO_CONFIG" -eq 1 ] || return 0
    info "deploying configuration"

    backup_and_copy "$REPO_DIR/hypr"        "$HOME/.config/hypr"
    backup_and_copy "$REPO_DIR/quickshell/ii" "$HOME/.config/quickshell/ii"

    # Parrot/Debian ships a system hyprland.lua in /etc/xdg/hypr that loads
    # ~/.config/hypr/hyprland.lua afterwards — nothing else to do there.
    # Fedora Hyprland reads ~/.config/hypr/hyprland.lua directly.
    ok "config deployed (entry point: ~/.config/hypr/hyprland.lua)"
}

# ------------------------------------------------------------- 3. fixes -----
# These three fixes cover every failure mode seen on a fresh install:
#   a) session PATH missing ~/.nix-profile/bin  -> qs wrapper / cliphist not found
#   b) home-manager fonts never linked          -> missing Material Symbols icons
#   c) mako owns org.freedesktop.Notifications  -> ii notification popups dead
apply_fixes() {
    [ "$DO_FIXES" -eq 1 ] || return 0
    info "applying post-install fixes"

    # a) PATH: make sure the nix profile (if present) is on Hyprland's PATH.
    #    Harmless when nix is not installed — nonexistent dirs are skipped.
    local env_lua="$HOME/.config/hypr/custom/env.lua"
    if ! grep -q 'nix-profile/bin' "$env_lua" 2>/dev/null; then
        cat >> "$env_lua" <<'EOF'

-- [install.sh] Prepend the nix profile so `qs`/`cliphist` wrappers resolve
-- when Hyprland spawns processes (Debian/Parrot).
hl.env("PATH", os.getenv("HOME") .. "/.nix-profile/bin:" .. (os.getenv("PATH") or ""))
EOF
        ok "added nix-profile PATH prepend to custom/env.lua"
    else
        ok "custom/env.lua already has the PATH fix"
    fi

    # b) Fonts: link home-manager fontconfig snippets if they exist.
    #    Two layouts exist: ~/.nix/profile/etc/fontconfig/conf.d (profile
    #    install) or a /nix/store/*-home-manager-files generation (HM switch).
    local font_src=""
    if [ -d "$HOME/.nix/profile/etc/fontconfig/conf.d" ]; then
        font_src="$HOME/.nix/profile/etc/fontconfig/conf.d"
    else
        font_src="$(ls -dt /nix/store/*-home-manager-files 2>/dev/null | head -1)"
        [ -n "$font_src" ] && font_src="$font_src/.config/fontconfig/conf.d" || font_src=""
    fi
    if [ -n "$font_src" ] && [ -d "$font_src" ]; then
        mkdir -p "$HOME/.config/fontconfig/conf.d"
        local f
        for f in "$font_src"/*.conf; do
            [ -e "$f" ] || continue
            ln -sf "$f" "$HOME/.config/fontconfig/conf.d/$(basename "$f")"
        done
        fc-cache -f >/dev/null 2>&1 || true
        ok "linked home-manager fontconfig (Material Symbols now visible)"
    else
        warn "no nix fontconfig found — ensure a 'Material Symbols' font package is installed"
    fi

    # c) Notifications: exactly one daemon may own org.freedesktop.Notifications.
    #    Two takeover paths exist for mako:
    #      1. systemd: Parrot/Debian enables mako.service globally, which
    #         overrides a user-scope disable -> mask instead (mask always wins).
    #      2. D-Bus activation: /usr/share/dbus-1/services/fr.emersion.mako.service
    #         has no SystemdService= key, so dbus-daemon execs mako directly,
    #         bypassing systemd. Move that file aside (needs sudo).
    if systemctl --user list-unit-files mako.service >/dev/null 2>&1; then
        systemctl --user mask --now mako.service 2>/dev/null \
            || systemctl --user disable --now mako.service 2>/dev/null \
            || true
        ok "mako masked/disabled — systemd can no longer start it"
    fi
    local mako_dbus="/usr/share/dbus-1/services/fr.emersion.mako.service"
    if [ -e "$mako_dbus" ]; then
        if sudo -n true 2>/dev/null; then
            sudo mv "$mako_dbus" "${mako_dbus}.disabled" && ok "mako D-Bus activation disabled"
        else
            warn "mako can still be D-Bus-activated — run with sudo once:"
            warn "  sudo mv $mako_dbus ${mako_dbus}.disabled"
        fi
    fi
}

# ------------------------------------------------------------- 4. start -----
start_shell() {
    [ "$DO_CONFIG" -eq 1 ] || return 0
    [ "$DO_START" -eq 1 ] || { info "skipping shell restart (--no-start)"; return 0; }
    info "reloading Hyprland and (re)starting quickshell"
    hyprctl reload 2>/dev/null || warn "hyprctl reload failed (are you inside a Hyprland session?)"

    # Exactly one instance: kill any old one first, then start with the fixed PATH.
    # NOTE: match on cmdline, not comm — the nix wrapper's comm is ".quickshell-wra",
    # so `pkill -x quickshell` matches nothing.
    pkill -f "[q]uickshell -c ii" 2>/dev/null || true
    sleep 1
    if command -v qs >/dev/null 2>&1; then
        qsConfig=ii setsid nohup qs -c ii >/tmp/qs-ii.log 2>&1 < /dev/null &
        sleep 3
        if pgrep -f "quickshell -c ii" >/dev/null; then
            ok "quickshell ii started (log: /tmp/qs-ii.log)"
        else
            warn "quickshell did not stay up — check /tmp/qs-ii.log"
        fi
    else
        warn "qs not found on PATH — start manually after fixing PATH"
    fi
}

install_deps
deploy_config
apply_fixes
start_shell

echo
ok "done."
info "keybinds reference: ~/.config/hypr/hyprland/keybinds.lua  (Super = Mod4)"
info "verify bar:   hyprctl layers | grep quickshell"
info "verify notif: gdbus call --session --dest org.freedesktop.Notifications \\
      --object-path /org/freedesktop/Notifications \\
      --method org.freedesktop.Notifications.Notify test 0 '' hello world '[]' '{}' 10000"
