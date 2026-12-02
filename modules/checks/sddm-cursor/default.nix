# Guards the SDDM greeter's cursor against a silent regression on a nixpkgs or
# cursor-package bump. The greeter runs under weston, which draws the pointer
# from `[shell] cursor-theme` in a weston.ini this repo generates
# (modules/features/sddm), and it can only find that theme via XCURSOR_PATH on
# the compositor command. If any of those assumptions breaks, the login
# screen simply shows no cursor — which a build cannot otherwise observe. This
# makes it a build failure instead of a papercut the human only notices at
# logout.
#
# It reads the *actual* portable config (self.nixosConfigurations.portable), not
# a copy, so it tracks whatever modules/features/sddm and the nixpkgs SDDM
# module actually produce. `nix flake check` already needs the private inputs
# (the rig check), so this adds no new credential requirement.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      cfg = self.nixosConfigurations.portable.config;

      # Keep in sync with the cursor-theme in modules/features/sddm/default.nix.
      cursorTheme = "BreezeX-RosePine-Linux";
      themeDir = "${pkgs.rose-pine-cursor}/share/icons/${cursorTheme}";

      compositorCommand = cfg.services.displayManager.sddm.wayland.compositorCommand;
      # The command is `... weston ... -c <weston.ini>`; pull out the .ini token.
      westonIni = lib.findFirst (s: lib.hasSuffix ".ini" s) "" (lib.splitString " " compositorCommand);
      # libwayland-cursor finds the theme via XCURSOR_PATH, not XDG_DATA_DIRS;
      # assert our command still points it at the system icon dir.
      xcursorPathOk = lib.hasInfix "XCURSOR_PATH=/run/current-system/sw/share/icons" compositorCommand;
    in
    {
      checks.sddm-cursor =
        pkgs.runCommand "sddm-cursor-check"
          {
            nativeBuildInputs = [ pkgs.gnugrep ];
          }
          ''
            set -eu

            # 1. The theme the greeter names still ships in the cursor package.
            if ! test -d ${themeDir}/cursors; then
              echo "error: rose-pine-cursor no longer provides '${cursorTheme}'" >&2
              echo "       update cursor-theme in modules/features/sddm (and the session's hypr-vars.lua)" >&2
              exit 1
            fi

            # 2. The weston.ini the greeter is launched with still names it via
            #    [shell], i.e. our compositorCommand override is still in effect.
            if [ -z "${westonIni}" ]; then
              echo "error: compositorCommand has no weston.ini — did modules/features/sddm change?" >&2
              exit 1
            fi
            if ! grep -qx '\[shell\]' ${westonIni}; then
              echo "error: ${westonIni} has no [shell] section — the greeter cursor fix is missing" >&2
              exit 1
            fi
            if ! grep -qx 'cursor-theme=${cursorTheme}' ${westonIni}; then
              echo "error: ${westonIni} does not set cursor-theme=${cursorTheme}" >&2
              exit 1
            fi

            # 3. The compositor command still sets XCURSOR_PATH — how
            #    libwayland-cursor finds the theme (it does not read XDG_DATA_DIRS).
            if [ "${if xcursorPathOk then "yes" else "no"}" != "yes" ]; then
              echo "error: compositorCommand lost XCURSOR_PATH — weston cannot find the cursor theme" >&2
              exit 1
            fi

            touch $out
          '';
    };
}
