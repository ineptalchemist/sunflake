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
          pin      pin the running system as a boot-menu profile
          unpin    remove a pinned boot-menu profile
          flatpak  Flatpak drift loop: status, reconcile, promote
          help     this text

        pin takes an optional name and source:
          rebuild pin [NAME] [SOURCE]

        NAME defaults to a timestamp; SOURCE defaults to /run/current-system.
        SOURCE may be a generation link such as
        /nix/var/nix/profiles/system-42-link. Pins live under
        /nix/var/nix/profiles/system-profiles/ and each has one generation, so
        the normal ten-generation limit does not cycle them out.

        flatpak wraps sunflake-flatpak (modules/features/flatpak):
          rebuild flatpak              status: live installs vs Nix declaration
          rebuild flatpak status --json  machine-readable, for agents
          rebuild flatpak reconcile    reinstall missing declared apps
          rebuild flatpak promote APP [--pinned]
                                       print the Nix snippet for a hand-installed
                                       app; paste it into
                                       modules/features/flatpak/_profiles/ or
                                       extraPackages, then run 'rebuild sys'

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

          # Otherwise the usual places, in order. On `portable` the canonical
          # checkout is the ricebuddy workspace, so prefer it over the legacy
          # host checkout; other hosts fall through to `~/Projects/sunflake`.
          local d
          for d in \
            "/srv/buddy/ricebuddy/repositories/sunflake" \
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
          warn_untracked "$REPO"
          # `-b backup` renames a pre-existing real file (e.g. a stock
          # ~/.config/fish/config.fish on a fresh home) instead of aborting the
          # whole switch on a collision. The old file keeps a `.backup` suffix.
          exec nix run "$REPO#home-manager" -- switch -b backup --flake "$REPO#$HM_USER@$HOST"
        }

        cmd_news() {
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

        # A pinned build is a separate system profile with one generation. The
        # bootloader reads the current generation of every system profile, so a
        # pin stays in the menu even when the normal profile cycles past the
        # ten-generation limit.
        cmd_pin() {
          local name="''${1:-$(date +%Y-%m-%d-%H%M)}"
          local source="''${2:-/run/current-system}"
          local profile="/nix/var/nix/profiles/system-profiles/pinned-$name"

          [ -n "$name" ] || die "pin name must not be empty"
          case "$name" in
            *[!A-Za-z0-9._-]*) die "pin name '$name' may only contain letters, digits, dot, dash and underscore" ;;
          esac

          [ -f "$source/boot.json" ] \
            || die "$source is not a NixOS system (no boot.json)"
          if [ -e "$profile" ]; then
            die "pin '$name' already exists; choose another name or run: rebuild unpin $name"
          fi

          sudo nix-env --profile "$profile" --set "$source" \
            || die "could not create the pinned profile"
          sudo /run/current-system/bin/switch-to-configuration boot \
            || die "pinned profile created, but the bootloader update failed"

          printf 'Pinned %s as [pinned-%s].\n' "$source" "$name" >&2
          printf 'Remove it with: rebuild unpin %s\n' "$name" >&2
        }

        cmd_unpin() {
          local name="''${1:-}"
          local profile

          [ -n "$name" ] || die "usage: rebuild unpin NAME"
          case "$name" in
            *[!A-Za-z0-9._-]*) die "pin name '$name' may only contain letters, digits, dot, dash and underscore" ;;
          esac
          profile="/nix/var/nix/profiles/system-profiles/pinned-$name"
          [ -e "$profile" ] || die "no pinned profile '$name'"

          sudo rm -f "$profile" "$profile"-*-link
          sudo /run/current-system/bin/switch-to-configuration boot \
            || die "pinned profile removed, but the bootloader update failed"

          printf 'Unpinned %s.\n' "$name" >&2
        }

        # The Flatpak drift loop: status by default, plus the reconcile and
        # promote subcommands of sunflake-flatpak. sunflake-flatpak is installed
        # system-side by modules/features/flatpak, so this works even when the
        # home config is broken.
        cmd_flatpak() {
          local sub="''${1:-status}"
          case "$sub" in
            status|reconcile) shift 2>/dev/null || true; exec sunflake-flatpak "$sub" "$@" ;;
            export|promote) shift 2>/dev/null || true; exec sunflake-flatpak export "$@" ;;
            *) die "usage: rebuild flatpak [status|reconcile|promote] — unknown '$sub'" ;;
          esac
        }

        # System first: it is the boot-critical half, so a later failure in the
        # home half still leaves a working machine.
        cmd_all() {
          warn_untracked "$REPO"
          printf 'rebuild: system…\n' >&2
          sudo nixos-rebuild switch --flake "$REPO#$HOST"
          printf 'rebuild: home…\n' >&2
          nix run "$REPO#home-manager" -- switch -b backup --flake "$REPO#$HM_USER@$HOST"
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
          pin) cmd_pin "''${2:-}" "''${3:-}" ;;
          unpin) cmd_unpin "''${2:-}" ;;
          flatpak) shift 2>/dev/null || true; cmd_flatpak "$@" ;;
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
