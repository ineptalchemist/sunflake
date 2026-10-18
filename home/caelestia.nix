# Caelestia, the desktop shell (Quickshell/QML), run inside the Hyprland
# session. Its module comes from upstream's flake, not nixpkgs — see flake.nix.
{ lib, ... }: {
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

  # Upstream's unit says `Restart=on-failure`, which does not cover a *clean*
  # exit — and a clean exit is what a second shell invocation produces when it
  # asks the running instance to quit over IPC ("Exiting due to IPC request",
  # status 0). The unit then stays dead, the shell is gone, and with it the
  # lock: SUPER+L does nothing because nothing registers `caelestia:lock`.
  #
  # `always` makes this unit the shell's single, self-healing owner. A side
  # benefit is the record: systemd journals the exit status or signal of every
  # attempt, which `on-failure` never wrote for the clean exits above. It does
  # not make a stray `caelestia shell` safe — keep the unit the only launcher.
  systemd.user.services.caelestia.Service.Restart = lib.mkForce "always";
}
