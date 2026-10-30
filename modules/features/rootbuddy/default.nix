# rootbuddy: the user-space break-glass agent.
#
# It runs as the human `user`, outside the buddybox sandbox, so it can reach
# the GUI, the user systemd manager and the config the three sandboxed buddies
# cannot. There is no uid-2000 account: rootbuddy is an account-less command.
#
# The host supplies what the rig cannot:
#   * a `rootbuddy` command, guarded to the human account and a TTY;
#   * pre-session snapper snapshots of /home and /srv;
#   * a resource-limited systemd user scope (no mount/user namespace, so sudo
#     still works);
#   * a `sudo` wrapper with a zenity askpass and a per-command password prompt;
#   * a dedicated OpenCode data/state/cache tree, with `--standalone` so it
#     does not share the host agent's service or sessions.
#
# The rig itself owns the toolbelt and the safety policy. It pre-allows only
# read-only tools; git, btrfs, systemctl, hyprctl, curl, ps and the rest of the
# system PATH are available but need a harness approval, and the destructive
# git/btrfs subcommands are hard denies.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      lib = pkgs.lib;

      entrypoint = inputs.rootbuddy.rigs.${system}.rootbuddy-rig.entrypoint;

      human = "user";
      humanHome = "/home/user";
      repo = "/srv/buddy/ricebuddy/repositories/sunflake";

      askpass = pkgs.writeShellApplication {
        name = "rootbuddy-askpass";
        runtimeInputs = [ pkgs.zenity ];
        text = ''
          exec zenity --password --title='rootbuddy: sudo password'
        '';
      };

      sudoWrapper = pkgs.writeShellApplication {
        name = "sudo";
        runtimeInputs = [ pkgs.util-linux ];
        text = ''
          # Keep an audit trail; the password itself is never logged.
          logger -t rootbuddy-sudo -- "$*" || true

          # Do not reuse a timestamp cached in the human's terminal: every
          # privileged command is a fresh human input.
          /run/wrappers/bin/sudo -k || true

          if [ -n "''${WAYLAND_DISPLAY:-}''${DISPLAY:-}" ]; then
            export SUDO_ASKPASS=${askpass}/bin/rootbuddy-askpass
            exec /run/wrappers/bin/sudo -A "$@"
          fi

          # No graphical session: sudo can still prompt on a real TTY, but the
          # harness's shell is usually not one. Let it fail rather than run
          # without the password.
          exec /run/wrappers/bin/sudo "$@"
        '';
      };

      rootbuddy = pkgs.writeShellApplication {
        name = "rootbuddy";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.snapper
          pkgs.systemd
        ];
        text = ''
          if [ "$(id -un)" != "${human}" ]; then
            echo "rootbuddy: run this as ${human}, not $(id -un)" >&2
            exit 1
          fi

          if [ ! -t 0 ]; then
            echo "rootbuddy: run this from a terminal in the ${human} session" >&2
            exit 1
          fi

          cat >&2 <<'EOF'
          rootbuddy: user-space break-glass agent.
          Not sandboxed. Sudo commands ask for your password in a GUI dialog.
          A pre-session snapshot of /home and /srv is taken first.
          EOF

          export HOME="${humanHome}"
          export XDG_DATA_HOME="$HOME/.local/share/rootbuddy"
          export XDG_STATE_HOME="$HOME/.local/state/rootbuddy"
          export XDG_CACHE_HOME="$HOME/.cache/rootbuddy"
          mkdir -p "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

          # The human's git/GitHub/Nix config stays available; the agent's
          # OpenCode data does not.
          export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
          export GH_CONFIG_DIR="$HOME/.config/gh"
          export NIX_USER_CONF_FILES="$HOME/.config/nix/nix.conf"
          unset SSH_AUTH_SOCK

          export PATH="${sudoWrapper}/bin:$PATH"

          case "''${TERM:-}" in
            "" | dumb) export TERM=xterm-256color ;;
          esac

          if [ "''${ROOTBUDDY_NO_SNAPSHOT:-0}" != 1 ] \
            && [ "''${1:-}" != "--help" ] && [ "''${1:-}" != "-h" ] \
            && command -v snapper >/dev/null 2>&1; then
            snapper -c home create -d "before rootbuddy $(date -Iseconds)" -u rootbuddy -p >&2 \
              || echo "rootbuddy: could not snapshot /home; continuing" >&2
            snapper -c srv create -d "before rootbuddy $(date -Iseconds)" -u rootbuddy -p >&2 \
              || echo "rootbuddy: could not snapshot /srv; continuing" >&2
          fi

          if [ -d "${repo}" ]; then
            cd "${repo}"
          else
            cd "$HOME"
          fi

          # Placement matters: `opencode --standalone` for the TUI and global
          # flags, but `opencode run --standalone` for a subcommand.
          if [ "$#" -eq 0 ]; then
            set -- --standalone
          elif [ "$1" = "run" ]; then
            shift
            set -- run --standalone "$@"
          else
            case "$1" in
              -*) set -- --standalone "$@" ;;
            esac
          fi

          if [ "''${ROOTBUDDY_NO_SCOPE:-0}" = 1 ]; then
            exec "${entrypoint}/bin/opencode" "$@"
          fi

          exec systemd-run --user --scope --quiet --collect \
            -p MemoryMax=75% -p CPUQuota=400% -p TasksMax=512 \
            -- "${entrypoint}/bin/opencode" "$@"
        '';
      };

      check = pkgs.runCommand "rootbuddy-launcher-check" { } ''
        grep -q -- 'run this as ${human}' ${lib.getExe rootbuddy}
        grep -q -- 'systemd-run --user --scope' ${lib.getExe rootbuddy}
        grep -q -- 'snapper -c home create' ${lib.getExe rootbuddy}
        grep -q -- 'snapper -c srv create' ${lib.getExe rootbuddy}
        grep -q -- 'XDG_DATA_HOME' ${lib.getExe rootbuddy}
        grep -q -- '--standalone' ${lib.getExe rootbuddy}
        grep -q -- '${entrypoint}/bin/opencode' ${lib.getExe rootbuddy}
        grep -q -- '/run/wrappers/bin/sudo -A' ${lib.getExe sudoWrapper}
        grep -q -- 'SUDO_ASKPASS' ${lib.getExe sudoWrapper}
        grep -q -- 'zenity --password' ${lib.getExe askpass}
        ! grep -q -- 'machinectl' ${lib.getExe rootbuddy}
        ! grep -q -- 'NOPASSWD' ${lib.getExe rootbuddy} ${lib.getExe sudoWrapper}
        touch $out
      '';
    in
    {
      packages = {
        inherit rootbuddy;
        rootbuddy-sudo = sudoWrapper;
        rootbuddy-askpass = askpass;
      };

      checks.rootbuddy = check;
    };

  flake.nixosModules.rootbuddy = { pkgs, ... }: {
    key = "sunflake:rootbuddy";

    environment.systemPackages = [
      self.packages.${pkgs.stdenv.hostPlatform.system}.rootbuddy
    ];
  };
}
