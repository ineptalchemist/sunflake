# Fonts.
#
# These go in `fonts.packages`, which is the list fontconfig is actually
# pointed at — installing them via `environment.systemPackages` puts the files
# on disk and leaves them invisible to every application. Nothing has fonts by
# default, so an empty list means a browser falls back to whatever glyphs it
# can scrape together.
{ ... }: {
  flake.nixosModules.fonts = { pkgs, ... }: {
    key = "sunflake:fonts";

    # Populate /usr/share/fonts so Flatpak sandboxes (/run/host/fonts) see the
    # system font set rather than falling back to runtime defaults.
    fonts.fontDir.enable = true;

    fonts.packages = with pkgs; [
      dejavu_fonts # the safe sans/serif/mono default for the web
      # Document fidelity for LibreOffice and incoming Office files:
      # Liberation is metric-compatible with Arial/Times/Courier; Carlito and
      # Caladea do the same for Calibri and Cambria.
      liberation_ttf
      carlito
      caladea
      noto-fonts-color-emoji # emoji, including the colour ones
      # CJK. The old `noto-fonts-cjk` package was split into these two; without
      # them, CJK text in the browser, a PDF or a chat client is tofu.
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      nerd-fonts.jetbrains-mono # the monospace face, glyph-patched
      # The greeter's clock/date face (modules/features/sddm sets `Font` to it).
      # SDDM renders before any session on system fontconfig, so it has to be
      # here, not in Home Manager. The family name is exactly "Iosevka".
      iosevka
      nerd-fonts.symbols-only # icon glyphs alone, for bars and status widgets

      # Required by the desktop shell (Caelestia): Material Symbols is where
      # its icons come from and Rubik is its text face. The nixpkgs package
      # pins its own fontconfig for these, but that is a packaging detail this
      # config should not depend on — a missing icon font is invisible except
      # as empty boxes in the shell.
      material-symbols
      rubik
    ];

    # Trap: the old `nerdfonts` package was removed from nixpkgs; the set is
    # `nerd-fonts` and its members are attribute names like `jetbrains-mono`.
  };
}
