# The desktop shell: Caelestia, a Quickshell/QML application that runs inside
# the Hyprland session.
#
# This is a home-manager module (not a NixOS one) because Caelestia ships its
# own: it installs the shell and runs it as a systemd user service. The module
# itself comes from upstream's flake — see the note in modules/home-manager.nix
# and the caelestia input in flake.nix.
{ ... }: {
  programs.caelestia = {
    enable = true;

    # The CLI has to be enabled explicitly. The module only adds it to
    # `home.packages` when it is, and every screenshot, clipboard and emoji
    # feature is a CLI subcommand. Without it, `caelestia` exists only inside
    # the shell's *own* wrapped PATH — and a Hyprland keybind runs in the user's
    # session environment, not the shell's, so those bindings would fail with
    # "command not found". Verified against the built generation: the CLI is
    # absent from the profile without this line.
    cli.enable = true;

    # `package` stays at upstream's default — their own build, which is what
    # compiles Quickshell from source (8 derivations, measured). Overriding it
    # to a prebuilt `caelestia-shell` from nixpkgs-unstable is the lever if
    # that compile is unwanted, at the cost of pinning their Qt stack to a
    # different revision than they test against.

    # `systemd.enable` defaults to true, and `systemd.target` defaults to
    # home-manager's `wayland.systemd.target` — `graphical-session.target`.
    # Whether that target is actually *reached* depends on how the session is
    # started, which is the compositor's decision and not yet made. If the
    # shell never appears, that is the first thing to check.

    # `settings` and `extraConfig` are deliberately empty. The module writes
    # ~/.config/caelestia/shell.json only if one of them is set — and the
    # shell has its own settings GUI that writes the same file at runtime.
    # Leaving them empty means the shell owns its own configuration and Nix
    # and the GUI cannot disagree about it. Setting them later makes Nix the
    # owner; do not do both.
    #
    # If a declarative shell.json is ever wanted without that desync, the route
    # the NixOS wiki documents is a symlink out of the store —
    # `xdg.configFile."caelestia".source = config.lib.file.mkOutOfStoreSymlink …`
    # — so Nix owns the path while the file itself stays writable.
    #
    # Do NOT also add the wiki's `hl.on("hyprland.start", exec_cmd("caelestia
    # shell -d"))`. That is the *other* way to start the shell, and with
    # `systemd.enable` left on it would start a second one.
  };
}
