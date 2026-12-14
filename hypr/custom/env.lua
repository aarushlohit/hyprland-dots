local home_dir = os.getenv("HOME")

-- Nix install (dist-nix): nix profile binaries (qs, cliphist, matugen, hyprpicker, ...)
-- must be found before the distro's own copies, e.g. /usr/bin/qs is quickshell 0.3.0
-- which cannot load this config; the pinned nix wrapper (~0.2.1) can.
local path_old = os.getenv("PATH") or ""
if not path_old:find(home_dir .. "/.nix-profile/bin", 1, true) then
    hl.env("PATH", home_dir .. "/.nix-profile/bin:" .. path_old)
end
