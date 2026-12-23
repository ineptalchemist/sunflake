# Full-profile additions on top of the base desktop (home/desktop.nix).
#
# The full `user@<host>` configuration keeps the browser, editors, office and
# media app suite and the agent stack (Hermes, Albedo, Bonsai, Cognee). None of
# this is in `user@<host>-desktop`, the profile the installer prebuilds; a
# later `rebuild home` moves the same home-manager profile to this full set.
{
  inputs,
  pkgs,
  ...
}:
let
  # hermes-agent's flake never passes a release version into its Nix package,
  # so the install stamp reports baseVersion 0.0.0 and every plugin manifest's
  # `requires_hermes` gate rejects it. Override the stamp's version with the
  # latest upstream release; bump it when the flake input moves. The desktop
  # app is built from the same overridden package, so take it from this
  # attribute instead of the flake's separate `desktop` output.
  hermesVersion = "1.0.3";
  hermes = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
    version = hermesVersion;
  };
in
{
  # Package-only pin of the Albedo harness from the `albedo` flake input:
  # ~/.albedo config and the daemon launch stay as they are outside Nix.
  # services.albedo.enable is deliberately left off — that would adopt the
  # module's daemon service and settings management.
  programs.albedo.enable = true;

  # The full profile is the one with Zed (home/editor.nix), so the Caelestia
  # CLI writes its theme on every scheme change. home/caelestia.nix leaves the
  # toggle off by default for the base desktop.
  programs.caelestia.cli.settings.theme.enableZed = true;

  home.packages = with pkgs; [
    # Wrapped, not plain `hermes`: the cognee memory plugin's private runtime
    # venv (~/.cognee-plugin) loads manylinux wheels (numpy, onnxruntime,
    # lancedb), and those dlopen libstdc++ from the *running process*, which
    # nix-ld does not cover. LD_LIBRARY_PATH is set only for this wrapper so
    # hermes and the cognee server it spawns can find the C/C++ runtime,
    # without leaking the variable into every other program in the session.
    (writeShellScriptBin "hermes" ''
      export LD_LIBRARY_PATH="${stdenv.cc.cc.lib}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      exec ${hermes}/bin/hermes "$@"
    '')
    hermes.hermesDesktop

    # The larger desktop app suite. Everyday utilities (file manager, viewer,
    # mixer, media player, archive manager) stay in home/desktop.nix.
    kdePackages.kamoso # webcam photos/video; Qt, so it follows the shell's scheme
    # Visual git clients. Both are free (MIT) and stay on plain git state, so
    # an agent can keep committing in the same checkout while they are open.
    gittyup # native Qt history browser, line staging
    github-desktop # GitHub's own Electron client
    mission-center # GUI system monitor; btop remains the CLI view
    # Backups. pika-backup is the GUI for borg repositories, usually an
    # external disk; restic is the scriptable CLI in modules/system/cli. A
    # scheduled restic timer needs a destination and a password in sops, so
    # that is deliberately not guessed here — docs/backup.md has the options.
    pika-backup
    libreoffice # native, so the GTK theme applies; PDFs stay with Zathura
  ];

  # Default handlers for the full suite's apps. `home/desktop.nix` owns the
  # base desktop associations and `home/browser.nix` fills the browser entries.
  xdg.mimeApps.defaultApplications = {
    # Zed (home/editor.nix). `text/plain` is the important one: the Zen module
    # claims it as a mkDefault, and this is what stops `xdg-open README.md` from
    # opening a browser. The remaining entries are the code and data types Zed
    # actually edits.
    "text/plain" = "dev.zed.Zed.desktop";
    "application/x-zerosize" = "dev.zed.Zed.desktop";
    "application/json" = "dev.zed.Zed.desktop";
    "application/toml" = "dev.zed.Zed.desktop";
    "application/yaml" = "dev.zed.Zed.desktop";
    "text/yaml" = "dev.zed.Zed.desktop";
    "text/markdown" = "dev.zed.Zed.desktop";
    "text/x-nix" = "dev.zed.Zed.desktop";
    "text/x-lua" = "dev.zed.Zed.desktop";

    # LibreOffice, native from home.packages above. These are the generic
    # desktop ids the nixpkgs package exports; writer/calc/impress are named
    # explicitly rather than putting LibreOffice in
    # `defaultApplicationPackages`, because Writer also advertises `text/plain`
    # (Zed owns that) and Draw advertises PDF (Zathura owns it).
    "application/msword" = "writer.desktop";
    "application/rtf" = "writer.desktop";
    "application/vnd.oasis.opendocument.text" = "writer.desktop";
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = "writer.desktop";

    "application/vnd.ms-excel" = "calc.desktop";
    "text/csv" = "calc.desktop";
    "application/vnd.oasis.opendocument.spreadsheet" = "calc.desktop";
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" = "calc.desktop";

    "application/vnd.ms-powerpoint" = "impress.desktop";
    "application/vnd.oasis.opendocument.presentation" = "impress.desktop";
    "application/vnd.openxmlformats-officedocument.presentationml.presentation" = "impress.desktop";
  };

  systemd.user.sessionVariables = {
    # Point Hermes's `terminal.backend: docker` directly at Podman.
    HERMES_DOCKER_BINARY = "podman";
  };

  # The gateway unit is written by `hermes gateway install` with the raw
  # interpreter as ExecStart, so it never sees the `hermes` wrapper's
  # LD_LIBRARY_PATH. The cognee memory server it spawns loads numpy from
  # manylinux wheels, which need libstdc++ from the running process. A drop-in
  # rather than the unit itself: hermes regenerates the main unit, drop-ins
  # survive that.
  xdg.configFile."systemd/user/hermes-gateway.service.d/10-ld-library-path.conf".text = ''
    [Service]
    Environment="LD_LIBRARY_PATH=${pkgs.stdenv.cc.cc.lib}/lib"
    # The generated unit hardcodes the FHS PATH, so the gateway cannot see the
    # Nix profile: `docker` (podman's dockerCompat shim) and `hermes` itself are
    # invisible, and Hermes's docker terminal backend reports "Docker is not
    # installed". The user manager already carries the session PATH; restore it.
    Environment="PATH=%h/.nix-profile/bin:/nix/profile/bin:/etc/profiles/per-user/user/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:/run/wrappers/bin:/usr/local/bin:/usr/bin:/bin"
  '';
}
