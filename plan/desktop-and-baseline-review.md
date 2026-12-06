# Desktop wiring and baseline completeness review

Status: **baseline fixes applied in tree** (2026-12-06); optional follow-ups
remain open below.

## 1. End-to-end wiring: boot → greeter → login → session → compositor

### Boot, storage and accounts
- `systemd-boot` (`modules/system/boot`, 10-generation limit plus `rebuild pin`
  profiles) → systemd stage 1 initrd → LUKS (`cryptroot` + `vault` via `disko`)
  → btrfs subvolumes (`@`, `@nix`, `@home`, `@agents` + `.snapshots`).
- On `portable`, `modules/features/sops` decrypts `user-password` and
  `root-password` with `neededForUsers = true` and sets
  `users.mutableUsers = false`.
- `tower` has `_disko.nix`, `snapper`, and `/data` tmpfiles, while `tower` and
  `server` do not yet import `self.nixosModules.sops`. `modules/features/firstboot`
  remains unused in the tree.

### Display manager and greeter (`modules/features/sddm`)
- SDDM 0.21 runs Wayland-native (`wayland.enable = true`) on VT1 over Weston's
  kiosk shell with the Qt6 `sddm-astronaut` theme.
- QML dependencies (`qtsvg`, `qtmultimedia`, `qtvirtualkeyboard`) are wired
  through `services.displayManager.sddm.extraPackages`.
- The late `wl_pointer` serial-0 race in Weston 15.0.1 is patched via
  `patches/weston-pointer-enter-serial.patch`, cursor theme variables are
  injected into the greeter via `General.GreeterEnvironment` and
  `Theme.CursorTheme`/`CursorSize`, and `modules/checks/sddm-cursor` guards all
  of these in `nix flake check`.
- **Tightened in this pass:**
  1. `modules/features/sddm` now installs `pkgs.rose-pine-cursor` in its own
     `environment.systemPackages` so `/run/current-system/sw/share/icons` has
     the theme even on a host that does not import `modules/features/flatpak`.
  2. `RoundCorners` in `sddm-astronaut` is aligned to `"10"` to match
     `home/hypr-vars.lua` and `home/caelestia.nix` on the 1.6× scale grid.
  3. `modules/features/hyprland` sets
     `services.displayManager.defaultSession = lib.mkDefault "hyprland-uwsm"`,
     so SDDM's `DefaultSession` explicitly targets `hyprland-uwsm.desktop`
     rather than relying on `-` sorting before `.` at row 0.

### Login, PAM, UWSM and session lifecycle
- `sddm-helper` → PAM (`login` substack unlocks `gnome-keyring`) →
  `uwsm start -e -D Hyprland hyprland.desktop` on VT2 →
  `graphical-session.target`.
- `programs.hyprland.withUWSM = true` (`modules/features/hyprland`) is paired
  with `wayland.windowManager.hyprland.systemd.enable = false`
  (`home/hyprland.nix`) so only UWSM owns the session targets.
- `session.commands.logout` in `home/caelestia.nix` calls
  `${pkgs.uwsm}/bin/uwsm stop` so logout shuts the session down cleanly instead
  of triggering `Session.Terminate()` and `SIGABRT`ing Hyprland.
- Session lock recovery (`misc.allow_session_lock_restore = true`, `SUPER + L`
  marked `locked = true`, `Restart = "always"` and empty `X-Restart-Triggers` on
  `caelestia.service`) prevents the `ext-session-lock-v1` crash loop.
- Hardware switches belong to `systemd-logind` (`modules/system/logind` and
  `modules/system/power`), while `IdleAction = "ignore"` leaves idle lock (15m),
  DPMS off (20m), and battery suspend (30m) to Caelestia.

### Compositor, shell, portals and input
- Single-writer ownership across `~/.config/hypr/` (Home Manager recursive link
  except runtime `scheme/current.lua`, tested by `checks.hypr-lua`) and
  `~/.config/caelestia/shell.json` (`force = true`).
- **Tightened in this pass:**
  - `modules/system/session` adds
    `xdg.portal.config.common."org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ]`
    so sandboxed apps requesting the Secret portal interface under
    `xdg-desktop-portal >= 1.17` route to `gnome-keyring` instead of falling
    into `default = [ "gtk" ]`.
  - `home/caelestia.nix` ships the upstream 5-line `NoDisplay=true`
    `org.quickshell.desktop` entry under `xdg.dataFile` so `xdg-desktop-portal`
    resolves Caelestia's app ID without logging
    `App info not found for 'org.quickshell'` on every login.
  - `home/hypr/hyprland.lua` binds `XF86AudioMicMute` (`locked = true`) to
    `wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle` alongside the speaker mute
    and volume keys.
- **Note for non-Gram hardware:** the three-finger double-tap close binding in
  `home/hypr/hyprland.lua` is device-scoped to
  `pxic2642:00-04ca:00b1-touchpad` (the LG Gram's touchpad).

## 2. Baseline completeness fixes applied

1. **Removable media filesystems (`exfat` and `ntfs`):**
   `modules/system/hardware/default.nix` now includes `"exfat"` and `"ntfs"` in
   `boot.supportedFilesystems`. NixOS's filesystem modules automatically pull
   `pkgs.exfatprogs` (`mkfs.exfat`, `fsck.exfat`) and `pkgs.ntfs3g` into
   `system.fsPackages`, so formatting, checking, and mounting SD cards and
   external drives in Thunar and GNOME Disks (`udisks2`) works out of the box.
2. **Nix daemon CPU and I/O scheduling:**
   `modules/system/nix/default.nix` sets `nix.daemonCPUSchedPolicy = "batch"`
   and `nix.daemonIOSchedClass = "idle"`, keeping the compositor, audio, and
   interactive session responsive during heavy background builds and sandbox
   check loops.
3. **Early OOM protection and magic SysRq (`modules/system/memory`):**
   `services.earlyoom` is enabled (`freeMemThreshold = 5`,
   `freeSwapThreshold = 10`, process-group kill `-g`) with `--prefer` targeting
   compilers, Nix builders and browser content processes and `--avoid`
   protecting `Hyprland`, `caelestia-shell`, `sddm`, `sshd` and `systemd`.
   `boot.kernel.sysctl."kernel.sysrq" = 176` enables the safe sync/remount-ro/reboot
   SysRq mask.
4. **Local DNS caching and `.local` mDNS (`modules/system/network`):**
   `services.resolved` is enabled (`MulticastDNS = false` so UDP 5353 does not
   collide with Avahi), and `services.avahi` is enabled with `nssmdns4 = true`
   and `openFirewall = true` for `.local` LAN discovery.
5. **Automatic timezone on desktop hosts (`modules/system/session`):**
   `services.automatic-timezoned.enable = true` keeps the timezone current on
   `portable` and `tower` via GeoClue2 and `systemd-timedated` (removing the
   static `time.timeZone = "UTC"` overrides from those two hosts so
   `automatic-timezoned` can set `time.timeZone = null`). `server` stays on UTC.
6. **`tower` VA-API hardware decode (`modules/hosts/tower/configuration.nix`):**
   Added `pkgs.nvidia-vaapi-driver` to `hardware.graphics.extraPackages` and
   `pkgs.libva-utils` to `environment.systemPackages` so `tower` matches
   `portable`'s hardware decode setup.

## 3. Open completeness candidates (for future slices)

- **Prebuilt `nix-index` database:** `nix-index` and `comma` (`,`) are in
  `modules/system/cli`, but `comma` needs `nix-index` run once (or
  `nix-index-database`) before it can resolve commands.
- **Printing and scanning:** `services.printing` (CUPS) and `hardware.sane`
  remain absent until needed.
