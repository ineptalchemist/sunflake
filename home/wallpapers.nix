# The wallpaper set, installed into the user's Pictures directory.
#
# Caelestia scans `~/Pictures/Wallpapers` recursively
# (`Paths.wallsdir` in the shell), so putting the files there is the whole
# integration: the launcher's wallpaper drawer, the Nexus picker and the
# `caelestia wallpaper` CLI all see them without another setting.
#
# Home Manager links each file into the store. The shell only reads the
# images, so a read-only link is fine. The *current* wallpaper is runtime
# state (`~/.local/state/caelestia/wallpaper/path.txt`), owned by the CLI —
# the activation below seeds it only when it does not exist yet.
{ lib, ... }:
let
  files = [
    "ismail-inceoglu-carrotland.jpeg"
    "ismail-inceoglu-eytamsa.jpeg"
    "ismail-inceoglu-mid-stop.jpeg"
    "ismail-inceoglu-the-great-escape.jpeg"
  ];

  # What `portable` was showing before the reinstall; a fresh home starts here
  # rather than on the shell's built-in fallback.
  default = "ismail-inceoglu-eytamsa.jpeg";
in
{
  home.file = builtins.listToAttrs (
    map (name: {
      name = "Pictures/Wallpapers/${name}";
      value.source = ../wallpapers + "/${name}";

      # The machine already has these as ordinary files. `force` lets Home
      # Manager replace them with store links instead of aborting activation
      # with "would be clobbered"; the content is byte-identical.
      value.force = true;
    }) files
  );

  home.activation.seedCaelestiaWallpaper = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    stateFile="$HOME/.local/state/caelestia/wallpaper/path.txt"
    if [ ! -e "$stateFile" ]; then
      mkdir -p "$(dirname "$stateFile")"
      printf '%s\n' "$HOME/Pictures/Wallpapers/${default}" > "$stateFile"
    fi
  '';
}
