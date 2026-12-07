# srt: Anthropic's sandbox runtime, wrapping the sandbox rig's OpenCode.
#
# This is an opt-in wrapper, not a replacement for the buddybox sandbox.
# `srt-opencode` runs the same rig entrypoint the sandbox uses, but under srt's
# bwrap + seccomp + proxy sandbox: writes are allow-listed, secrets are
# deny-read, and network is default-deny with a domain allow-list.
#
# Two differences from buddybox matter:
#
#   * srt keeps the caller's UID and uses the real home as its starting view.
#     The wrapper therefore gives OpenCode its own $HOME/XDG tree under
#     ~/.local/state/srt-opencode/home, so the sandbox cannot read the host's
#     OpenCode database/logs and two OpenCode instances do not share state.
#     The sandbox starts unauthenticated: log in inside it once
#     (`opencode auth login`) and the credential persists in that tree. Nothing
#     is copied from the host, so the agent can never read the host's provider
#     credentials — and buddybox's no-op copy is not repeated here.
#
#   * Nix builds need the daemon socket, which is a Unix socket. srt's Linux
#     seccomp blocks Unix sockets by default, so `allowAllUnixSockets` is on.
#     The session bus and user systemd socket are masked with denyRead, as in
#     buddybox's, so the keyring is still unreachable.
#
# The settings file is /etc/srt/opencode.json. It contains no secrets; the
# wrapper may be pointed at another settings file with SRT_SETTINGS for tests.
{ inputs, ... }:
{
  flake.nixosModules.srt =
    {
      config,
      pkgs,
      ...
    }:
    let
      system = pkgs.stdenv.hostPlatform.system;

      srt = pkgs.callPackage ../../../pkgs/sandbox-runtime.nix { };

      sandboxAgent = inputs.ricebuddy.rigs.${system}.ricebuddy-rig.entrypoint;

      userId =
        if config.users.users.user.uid == null then
          throw "srt: users.users.user.uid must be set on this host"
        else
          config.users.users.user.uid;
      userHome = config.users.users.user.home;
      repo = "${userHome}/Projects/sunflake";
      stateDir = "${userHome}/.local/state/srt-opencode";
      sandboxHome = "${stateDir}/home";

      settings = {
        network = {
          # The model provider and the sources a build may need. Add domains
          # here only when a tool actually needs them; the proxy denies the
          # rest by default.
          allowedDomains = [
            "opencode.ai"
            "*.opencode.ai"
            "models.dev"
            "github.com"
            "api.github.com"
            "codeload.github.com"
            "raw.githubusercontent.com"
            "cache.nixos.org"
            "channels.nixos.org"
            "releases.nixos.org"
            "registry.npmjs.org"
          ];
          deniedDomains = [ ];
          # The Nix daemon socket is a Unix socket. The bus and user systemd
          # socket are masked by denyRead below, so this does not expose the
          # keyring.
          allowAllUnixSockets = true;
        };

        filesystem = {
          # Read access is allowed by default in srt; these are the specific
          # regions that must stay hidden even inside an allowed parent.
          denyRead = [
            "${userHome}/.ssh"
            "${userHome}/.gnupg"
            "${userHome}/.config/nix"
            "${userHome}/.local/share/keyrings"
            "${userHome}/.config/gh"
            "${userHome}/.config/zen"
            "${userHome}/.mozilla"
            "${userHome}/.config/Proton Mail"
            "${userHome}/.config/Proton Pass"
            "${userHome}/.var/app"
            # Host OpenCode state: the sandbox has its own under stateDir.
            "${userHome}/.local/share/opencode"
            "${userHome}/.local/state/opencode"
            "${userHome}/.cache/opencode"
            # Do not hand the agent the host's local OpenCode service password.
            "${userHome}/.config/opencode/service.json"
            "${userHome}/.config/opencode/service-prod.json"
            "/run/user/${toString userId}/bus"
            "/run/user/${toString userId}/systemd/private"
          ];
          allowWrite = [
            repo
            stateDir
            "${userHome}/.cache/nix"
            "${userHome}/.local/state/nix"
            "/tmp"
            # The shared bonsai store: srt's sandbox allows reads by default but
            # writes are allow-listed, so the store must be named here too.
            "/srv/buddy/shared/bonsai"
          ];
          denyWrite = [ ];
        };
      };

      srtOpencode = pkgs.writeShellApplication {
        name = "srt-opencode";
        runtimeInputs = [
          srt
          pkgs.coreutils
        ];
        text = ''
          STATE_DIR="${stateDir}"
          SANDBOX_HOME="${sandboxHome}"
          SETTINGS="''${SRT_SETTINGS:-/etc/srt/opencode.json}"

          export HOME="$SANDBOX_HOME"
          export XDG_CONFIG_HOME="$SANDBOX_HOME/.config"
          export XDG_DATA_HOME="$SANDBOX_HOME/.local/share"
          export XDG_STATE_HOME="$SANDBOX_HOME/.local/state"
          export XDG_CACHE_HOME="$SANDBOX_HOME/.cache"
          mkdir -p "$STATE_DIR" "$SANDBOX_HOME" \
            "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

          # `opencode auth login` inside the sandbox is the only credential
          # source: nothing is copied from the host, and the login persists in
          # $SANDBOX_HOME/.local/share/opencode for later runs.

          cd "${repo}"

          # --standalone keeps OpenCode's server inside the sandbox; without it
          # the client would attach to the host's background server, which is
          # outside the sandbox and defeats the point. Placement matters:
          # `opencode --standalone` for the TUI and global flags, but
          # `opencode run --standalone` for a subcommand.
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

          exec "${srt}/bin/srt" --settings "$SETTINGS" -- \
            "${sandboxAgent}/bin/opencode" "$@"
        '';
      };
    in
    {
      key = "sunflake:srt";

      environment.systemPackages = [
        srt
        srtOpencode
      ];

      environment.etc."srt/opencode.json".text = builtins.toJSON settings;
    };
}
