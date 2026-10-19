# `rebuild` — the two switches this tree needs, as one command on PATH.
#
# User config is standalone (see modules/home-manager.nix), so a full update is
# two commands with different flake attributes:
#
#   sudo nixos-rebuild switch      --flake <repo>#<host>
#   nix run <repo>#home-manager -- switch --flake <repo>#user@<host>
#
# This wraps both, and installs launcher entries that open a terminal for the
# sudo prompt and hold it open for the result.
#
# Installed at the *system* level on purpose: it has to be reachable when the
# home config it repairs is broken, so it must not live in that config.
#
# The checkout is resolved at *runtime* (find_repo below), not baked in here:
# the flake is read from the git-tracked working tree, so a store copy would
# rebuild the last-switched revision and silently ignore your edits. The default
# is `~/Projects/sunflake`; moving the repo does not need a rebuild, only
# `SUNFLAKE_DIR`, a run from inside the repo, or one of the searched paths.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      lib = pkgs.lib;

      usageText = ''
        Usage: rebuild [COMMAND]

        One command for the two switches this flake needs. The checkout is found
        at runtime: SUNFLAKE_DIR, else the repository you are in, else a short
        list of usual locations. The host comes from uname; the home-manager
        user from the USER environment variable.

        Commands:
          sys      sudo nixos-rebuild switch      (system)
          home     home-manager switch            (user)
          all      sys, then home
          check    nix flake check
          dry      sudo nixos-rebuild dry-build
          news     home-manager news
          fmt      nix fmt
          env      print the resolved checkout, host and user
          help     this text

        Environment overrides: SUNFLAKE_DIR, SUNFLAKE_HOST, SUNFLAKE_USER
      '';

      rebuildScript = ''
        HOST="''${SUNFLAKE_HOST:-$(uname -n)}"
        HM_USER="''${SUNFLAKE_USER:-''${USER:-user}}"
        REPO=""

        die() { printf 'rebuild: %s\n' "$*" >&2; exit 1; }

        # A sunflake checkout: a flake, plus the module that makes it expose a
        # home-manager configuration at all.
        looks_like_sunflake() {
          [ -f "$1/flake.nix" ] && [ -f "$1/modules/home-manager.nix" ]
        }

        find_repo() {
          if [ -n "''${SUNFLAKE_DIR:-}" ]; then
            looks_like_sunflake "$SUNFLAKE_DIR" \
              || die "SUNFLAKE_DIR=$SUNFLAKE_DIR is not a sunflake checkout"
            printf '%s\n' "''${SUNFLAKE_DIR%/}"
            return
          fi

          # The repository the command is run from, when there is one.
          local top
          if top="$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null)" \
            && looks_like_sunflake "$top"; then
            printf '%s\n' "$top"
            return
          fi

          # Otherwise the usual places, in order.
          local d
          for d in \
            "$HOME/Projects/sunflake" \
            "$HOME/sunflake" \
            "$HOME/src/sunflake" \
            "$HOME/code/sunflake" \
            "$HOME/git/sunflake" \
            "$HOME/.local/share/sunflake" \
            "$HOME/.config/sunflake" \
            "/etc/sunflake"
          do
            if looks_like_sunflake "$d"; then
              printf '%s\n' "''${d%/}"
              return
            fi
          done

          die "no sunflake checkout found; set SUNFLAKE_DIR=/path/to/sunflake"
        }

        # Flakes read the git-tracked tree, so a new file that is not staged is
        # silently invisible — the failure this repository keeps hitting.
        warn_untracked() {
          [ -d "$1/.git" ] || return 0
          local untracked
          untracked="$(git -C "$1" ls-files --others --exclude-standard)" || return 0
          [ -n "$untracked" ] || return 0
          printf 'rebuild: WARNING — untracked files are invisible to the flake (git add them):\n' >&2
          while IFS= read -r f; do printf '  %s\n' "$f" >&2; done <<< "$untracked"
        }

        cmd_sys() {
          warn_untracked "$REPO"
          exec sudo nixos-rebuild switch --flake "$REPO#$HOST"
        }

        cmd_dry() {
          warn_untracked "$REPO"
          exec sudo nixos-rebuild dry-build --flake "$REPO#$HOST"
        }

        cmd_home() {
          if [ "$HOST" = server ]; then
            die "host 'server' is headless and has no home-manager configuration"
          fi
          warn_untracked "$REPO"
          exec nix run "$REPO#home-manager" -- switch --flake "$REPO#$HM_USER@$HOST"
        }

        cmd_news() {
          if [ "$HOST" = server ]; then
            die "host 'server' has no home-manager configuration"
          fi
          exec nix run "$REPO#home-manager" -- news --flake "$REPO#$HM_USER@$HOST"
        }

        cmd_check() {
          warn_untracked "$REPO"
          exec nix flake check "$REPO"
        }

        cmd_fmt() {
          exec nix fmt "$REPO"
        }

        cmd_env() {
          printf 'repo: %s\nhost: %s\nuser: %s\n' "$REPO" "$HOST" "$HM_USER"
        }

        # System first: it is the boot-critical half, so a later failure in the
        # home half still leaves a working machine.
        cmd_all() {
          warn_untracked "$REPO"
          printf 'rebuild: system…\n' >&2
          sudo nixos-rebuild switch --flake "$REPO#$HOST"
          if [ "$HOST" != server ]; then
            printf 'rebuild: home…\n' >&2
            nix run "$REPO#home-manager" -- switch --flake "$REPO#$HM_USER@$HOST"
          fi
        }

        COMMAND="''${1:-help}"

        case "$COMMAND" in
          help | -h | --help)
            printf '%s' ${lib.escapeShellArg usageText}
            exit 0
            ;;
          env) REPO="$(find_repo)"; cmd_env ;;
          sys | system) REPO="$(find_repo)"; cmd_sys ;;
          home) REPO="$(find_repo)"; cmd_home ;;
          news) REPO="$(find_repo)"; cmd_news ;;
          all) REPO="$(find_repo)"; cmd_all ;;
          check) REPO="$(find_repo)"; cmd_check ;;
          dry) REPO="$(find_repo)"; cmd_dry ;;
          fmt) REPO="$(find_repo)"; cmd_fmt ;;
          *) die "unknown command '$COMMAND' (try: rebuild help)" ;;
        esac
      '';

      rebuild = pkgs.writeShellApplication {
        name = "rebuild";
        runtimeInputs = with pkgs; [
          nix
          nixos-rebuild
          git
          coreutils # uname
        ];
        text = rebuildScript;
        meta.description = "Switch the sunflake system and home configs";
      };

      # One launcher entry per action. `ghostty -e` rather than `Terminal=true`:
      # this system has no xdg-terminal-exec for the latter to resolve to, and
      # the terminal is where the sudo prompt and the build log appear.
      # `--wait-after-command` holds the window open to read them.
      mkDesktop =
        slug: name: comment: args:
        pkgs.writeTextDir "share/applications/sunflake-${slug}.desktop" ''
          [Desktop Entry]
          Type=Application
          Name=Sunflake: ${name}
          Comment=${comment}
          Exec=ghostty --wait-after-command -e rebuild ${args}
          Icon=nix-snowflake
          Categories=System;
          Keywords=rebuild;nixos;sunflake;nix;
          Terminal=false
          StartupNotify=false
        '';

      desktop = pkgs.buildEnv {
        name = "sunflake-rebuild-desktop";
        paths = [
          (mkDesktop "system" "Rebuild system" "nixos-rebuild switch" "sys")
          (mkDesktop "home" "Rebuild home" "home-manager switch" "home")
          (mkDesktop "all" "Rebuild system and home" "system, then home" "all")
          (mkDesktop "check" "Check configuration" "nix flake check" "check")
          (mkDesktop "news" "Read home-manager news" "home-manager news" "news")
        ];
        pathsToLink = [ "/share" ];
      };
    in
    {
      packages.rebuild = pkgs.buildEnv {
        name = "sunflake-rebuild";
        paths = [
          rebuild
          desktop
        ];
        pathsToLink = [
          "/bin"
          "/share"
        ];
      };
    };

  flake.nixosModules.rebuild =
    { pkgs, ... }:
    {
      key = "sunflake:rebuild";

      environment.systemPackages = [
        self.packages.${pkgs.stdenv.hostPlatform.system}.rebuild
      ];
    };
}
