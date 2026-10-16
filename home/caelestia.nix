# Caelestia, the desktop shell (Quickshell/QML), run inside the Hyprland
# session. Its module comes from upstream's flake, not nixpkgs — see flake.nix.
{ ... }: {
  programs.caelestia = {
    enable = true;

    # Without this `caelestia` is absent from the user's PATH, and every
    # screenshot/clipboard/emoji keybind fails with "command not found": the
    # package only puts the CLI on the shell's own wrapped PATH.
    cli.enable = true;

    # `package` left at upstream's default (a Quickshell source build).
    # `systemd.enable` left on, targeting graphical-session.target.
    #
    # Two things not to do: set `settings`/`extraConfig` *and* use the shell's
    # settings GUI (both write shell.json), or add the wiki's
    # `hl.on("hyprland.start", exec_cmd("caelestia shell -d"))` — with the
    # service on that starts a second shell.
  };
}
