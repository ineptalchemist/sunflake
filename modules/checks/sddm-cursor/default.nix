# Guards the SDDM greeter's cursor against a silent regression on a nixpkgs or
# cursor-package bump. The greeter runs on weston's DRM backend, which draws the
# cursor the Qt6 greeter sends it over `wl_pointer.set_cursor`; the cursor comes
# from XCURSOR_THEME/XCURSOR_SIZE plus XCURSOR_PATH, which SDDM injects into the
# greeter from `[Theme] CursorTheme/CursorSize` and `[General] GreeterEnvironment`
# (modules/features/sddm). If any of those assumptions breaks, the login screen
# simply shows no cursor — which a build cannot otherwise observe. This makes it
# a build failure instead of a papercut the human only notices at logout.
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

      # Keep in sync with CursorTheme in modules/features/sddm/default.nix.
      cursorTheme = "BreezeX-RosePine-Linux";
      cursorSize = 24;
      themeDir = "${pkgs.rose-pine-cursor}/share/icons/${cursorTheme}";

      s = cfg.services.displayManager.sddm.settings;
      problems = lib.concatLists [
        (lib.optional (
          s.Theme.CursorTheme or "" != cursorTheme
        ) "settings.Theme.CursorTheme is not ${cursorTheme}")
        (lib.optional (
          s.Theme.CursorSize or 0 != cursorSize
        ) "settings.Theme.CursorSize is not ${toString cursorSize}")
        (lib.optional (
          !lib.hasInfix "XCURSOR_PATH=/run/current-system/sw/share/icons" (s.General.GreeterEnvironment or "")
        ) "General.GreeterEnvironment lost XCURSOR_PATH — the greeter cannot find the cursor theme")
      ];
    in
    {
      checks.sddm-cursor = pkgs.runCommand "sddm-cursor-check" { } ''
        set -eu

        # The theme the greeter names still ships in the cursor package.
        if ! test -d ${themeDir}/cursors; then
          echo "error: rose-pine-cursor no longer provides '${cursorTheme}'" >&2
          echo "       update CursorTheme in modules/features/sddm (and the session's hypr-vars.lua)" >&2
          exit 1
        fi

        ${lib.concatMapStringsSep "\n" (p: "echo \"error: ${p}\" >&2") problems}
        ${if problems == [ ] then "touch $out" else "exit 1"}
      '';
    };
}
