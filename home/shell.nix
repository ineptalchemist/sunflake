# The user's shell and terminal toolbelt, on every host — including `server`,
# which is why this file cannot live in `home/desktop.nix`: that one is
# graphical-only (polkit agent, cliphist, Qt plugin path).
#
# The theme story, in one place:
#
#   * The caelestia CLI owns the palette. The `theme` block in home/caelestia.nix
#     turns on `enableTerm`, which pushes OSC palette sequences into the running
#     terminals and saves them at ~/.local/state/caelestia/sequences.txt.
#   * A *new* terminal never sees those pushes, so `interactiveShellInit` below
#     re-emits the saved sequences at every interactive fish start — the same
#     trick the Caelestia dots' own fish config uses. This is what makes
#     ghostty windows opened after a scheme change follow it.
#   * Everything here that can name an ANSI colour or index does, so it re-tints
#     with the palette rather than pinning hex: `bat`'s built-in `ansi` theme,
#     eza's defaults, fzf, starship, yazi's default theme and zellij's built-in
#     `ansi` theme are all palette-indexed already. Nothing here needs a
#     generated file.
#
# On `server` the CLI does not exist (no Caelestia), so the cat is a no-op and
# starship/eza/etc. use the terminal defaults. That is the correct behaviour:
# there is no scheme to follow.
{ pkgs, ... }: {
  # Upstream's default is `notify`, which prints a single line to stderr and
  # pops a toast *only when DISPLAY is set*. Nothing in this tree exports
  # DISPLAY on a Hyprland/UWSM session, so news was effectively invisible.
  # `show` opens the pager on the unread and relevant entries after every
  # `home-manager switch` — the only place news can appear: home is standalone,
  # so `nixos-rebuild` never sees it, and `home-manager news` itself dumps the
  # whole history (`--unread` is not a CLI flag, it is reachable only through
  # this setting). It lives here, not in home/desktop.nix, so `server` gets it.
  news.display = "show";

  programs.fish = {
    enable = true;

    # The palette replay — see the header. `2> /dev/null` because the file only
    # exists after the first `caelestia scheme set` on the machine.
    interactiveShellInit = ''
      cat ~/.local/state/caelestia/sequences.txt 2> /dev/null
    '';

    # `ls` overrides the `mkDefault` alias Home Manager's eza module defines, so
    # it carries the flags where the plain `ls` would not. `cat`/`grep`/`find`/
    # `du`/`df`/`ps` are this repo's own taste; fish only applies aliases in
    # interactive shells, so scripts that call the real commands are unaffected.
    shellAliases = {
      ls = "eza --icons=auto --group-directories-first";
      cat = "bat";
      grep = "rg";
      find = "fd";
      du = "dust";
      df = "duf";
      ps = "procs";
    };

    # The dots' git abbreviations, minus `lg` — lazygit is not installed.
    shellAbbrs = {
      gd = "git diff";
      ga = "git add .";
      gc = "git commit -am";
      gl = "git log";
      gs = "git status";
      gst = "git stash";
      gsp = "git stash pop";
      gp = "git push";
      gpl = "git pull";
      gsw = "git switch";
      gsm = "git switch main";
      gb = "git branch";
      gbd = "git branch -d";
      gco = "git checkout";
      gsh = "git show";
    };
  };

  # Default prompt: starship's own colour names are ANSI names, so it follows
  # the palette without a config file of ours.
  programs.starship.enable = true;

  # `cd` learns; fish integration is what wires the hook up.
  programs.zoxide.enable = true;

  # Ctrl-R history and Ctrl-T file widgets. `--color` left alone: fzf's
  # defaults are already ANSI indices.
  programs.fzf.enable = true;

  # A theme that reads the terminal's 16 colours instead of pinning hex. The
  # CLI never writes a bat config, so this is the only writer.
  programs.bat = {
    enable = true;
    config.theme = "ansi";
  };

  # Icons on the `eza` alias; `ls` above carries its own copy because it is
  # defined here rather than by the module.
  programs.eza = {
    enable = true;
    icons = "auto";
    git = true;
    extraOptions = [ "--group-directories-first" ];
  };

  # The delta pager is declared system-wide in modules/features/git (as
  # /etc/gitconfig), not here: `programs.git` would claim ~/.config/git/config
  # as a read-only store link, and `gh auth setup-git` needs to write the
  # credential helper into the user layer.

  # Downloads its cache on first use (`tldr --update`); nothing to configure.
  programs.tealdeer.enable = true;

  # Its own default config; no theme to wire.
  programs.fastfetch.enable = true;

  # yazi's stock theme is already written in ANSI colour names — verified in
  # its `theme-dark.toml`, whose only hex values are file-type icon colours —
  # so the theme is left alone. Do not add `programs.yazi.theme` "to follow the
  # scheme": that would replace palette indexing with pinned hex.
  #
  # `compress.yazi` adds archive creation (`c a a`); extraction and preview are
  # built into Yazi and use the 7zz its package wraps, so the TUI needs no
  # archive manager. The plugin calls zip/tar/7zz, all already on the host.
  programs.yazi = {
    enable = true;

    plugins.compress = pkgs.yaziPlugins.compress;

    keymap.mgr.prepend_keymap = [
      {
        on = [
          "c"
          "a"
          "a"
        ];
        run = "plugin compress";
        desc = "Archive selected files";
      }
    ];
  };

  # zellij ships a theme named `ansi` that addresses the 16 palette entries
  # directly. `enableFishIntegration` is left alone (it defaults false here) —
  # it would auto-start zellij in every interactive shell.
  programs.zellij = {
    enable = true;
    settings.theme = "ansi";
  };

  # Two different browsers, on purpose:
  #
  #   * `nix-search-tv` searches the nixpkgs/Home Manager/NixOS indexes:
  #     "which package or option exists?" The `ns` wrapper is the package's own
  #     nixpkgs.sh, with fzf, less and xdg-open on its PATH; it is the one to
  #     run interactively.
  #   * `nix-inspect` browses the *evaluated* config tree: "what is the merged
  #     value at this path?" Run it from this checkout with
  #     `nix-inspect -p .`; bare `nix-inspect` reads /etc/nixos, which is not
  #     this tree.
  programs.nix-search-tv.enable = true;

  home.packages = with pkgs; [
    nix-inspect

    # Version control: Jujutsu (`jj`) and its TUI. `jj workspace add` gives
    # each agent its own working copy over one shared repository, which is the
    # isolation model the buddy checkouts use; lazyjj is the interactive view.
    jujutsu
    lazyjj

    # Git and GitHub in the terminal: lazygit is the interactive git view,
    # gh-dash a dashboard over the same gh session (PRs, issues, Actions).
    # Both are text UIs, so they stay readable and scriptable for an agent.
    lazygit
    gh-dash

    (writeShellApplication {
      name = "ns";
      runtimeInputs = [
        fzf
        nix-search-tv
        less
        nix
        xdg-utils
      ];
      text = builtins.readFile "${nix-search-tv.src}/nixpkgs.sh";
    })
  ];

  # `nix.gc` cleans the system profile; Home Manager generations are a separate
  # history and otherwise accumulate forever. Expire them on the same weekly
  # cadence as the rest of the maintenance timers; `Persistent` catches a run
  # missed while the machine was off.
  systemd.user.services.home-manager-expire = {
    Unit.Description = "Expire Home Manager generations older than 30 days";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.home-manager}/bin/home-manager expire-generations '-30 days'";
    };
  };

  systemd.user.timers.home-manager-expire = {
    Unit.Description = "Weekly Home Manager generation expiry";
    Timer = {
      OnCalendar = "weekly";
      Persistent = true;
      RandomizedDelaySec = "1h";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
