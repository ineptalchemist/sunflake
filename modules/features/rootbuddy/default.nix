# rootbuddy: the user-space break-glass agent.
#
# It runs as the human `user`, outside the buddybox sandbox, so it can reach
# the GUI, the user systemd manager and the config the three sandboxed buddies
# cannot. There is no uid-2000 account: rootbuddy is an account-less command.
#
# The host supplies what the rig cannot:
#   * a `rootbuddy` command, guarded to the human account and a TTY;
#   * pre-session snapper snapshots of /home and /agents;
#   * a system-scope launch (sudo) with a default-deny network filter and
#     resource limits. The system scope is what makes IPAddressDeny/Allow
#     effective: a user scope accepts the properties but does not enforce them
#     on this host;
#   * a local domain-allowlisting proxy, because the agent may only reach
#     127.0.0.1. Its allowlist is root-owned and editable with sudo;
#   * a `sudo` wrapper with a zenity askpass and a per-command password prompt;
#   * a dedicated OpenCode data/state/cache tree, with `--standalone` so it
#     does not share the host agent's service or sessions.
#
# The rig itself owns the toolbelt and the safety policy. It pre-allows only
# read-only tools; git, btrfs, systemctl, hyprctl, curl, ps and the rest of the
# system PATH are available but need a harness approval, and the destructive
# git/btrfs subcommands are hard denies.
#
# The network filter is accident reduction, not a security boundary. The Nix
# daemon (fixed-output derivations), the browser/user services, the model
# provider and the human's approved commands are outside it. The model
# provider and allowed domains are trusted; the rest is policy.
{ self, inputs, ... }:
let
  human = "user";
  humanHome = "/home/user";
  runtimeDir = "/run/user/1001";

  # The proxy port is also the only loopback service the system scope needs.
  proxyPort = 18889;
  proxyAllowlistFile = "/etc/rootbuddy/proxy.allow";

  # The proxy's editable allowlist. It is created once by activation, root
  # owned, and read by the user-level proxy service. Add a domain with sudo and
  # restart rootbuddy-proxy. The patterns cover both HTTP URLs and the
  # host:port form tinyproxy sees on CONNECT.
  proxyAllowlist = ''
    ^https?://([^/]+\.)*opencode\.ai(:[0-9]+)?(/|$)
    ^https?://([^/]+\.)*models\.dev(:[0-9]+)?(/|$)
    ^https?://([^/]+\.)*github\.com(:[0-9]+)?(/|$)
    ^https?://([^/]+\.)*githubusercontent\.com(:[0-9]+)?(/|$)
    ^https?://([^/]+\.)*nixos\.org(:[0-9]+)?(/|$)
    ^https?://([^/]+\.)*npmjs\.org(:[0-9]+)?(/|$)
    ^([^.]*\.)*opencode\.ai(:[0-9]+)?$
    ^([^.]*\.)*models\.dev(:[0-9]+)?$
    ^([^.]*\.)*github\.com(:[0-9]+)?$
    ^([^.]*\.)*githubusercontent\.com(:[0-9]+)?$
    ^([^.]*\.)*nixos\.org(:[0-9]+)?$
    ^([^.]*\.)*npmjs\.org(:[0-9]+)?$
  '';

  proxyConfigText = ''
    Port ${toString proxyPort}
    Listen 127.0.0.1
    Timeout 600
    Allow 127.0.0.1
    ConnectPort 443
    ConnectPort 80
    Filter "${proxyAllowlistFile}"
    FilterURLs On
    FilterDefaultDeny Yes
    FilterType ere
    LogLevel Info
  '';
in
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      lib = pkgs.lib;

      entrypoint = inputs.rootbuddy.rigs.${system}.rootbuddy-rig.entrypoint;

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

          # Keep the proxy environment for a privileged command that needs it.
          preserve="--preserve-env=HTTP_PROXY,HTTPS_PROXY,NO_PROXY,http_proxy,https_proxy,no_proxy"

          if [ -n "''${WAYLAND_DISPLAY:-}''${DISPLAY:-}" ]; then
            # Force the host's askpass even if the caller supplied -A and its
            # own SUDO_ASKPASS; a privileged command always asks the human.
            export SUDO_ASKPASS=${askpass}/bin/rootbuddy-askpass
            exec /run/wrappers/bin/sudo "$preserve" -A "$@"
          fi

          # No graphical session: sudo can still prompt on a real TTY, but the
          # harness's shell is usually not one. Let it fail rather than run
          # without the password.
          exec /run/wrappers/bin/sudo "$preserve" "$@"
        '';
      };

      runner = pkgs.writeShellApplication {
        name = "rootbuddy-run";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          export HOME=${humanHome}
          export USER=${human}
          export LOGNAME=${human}
          export XDG_DATA_HOME="$HOME/.local/share/rootbuddy"
          export XDG_STATE_HOME="$HOME/.local/state/rootbuddy"
          export XDG_CACHE_HOME="$HOME/.cache/rootbuddy"
          export GH_CONFIG_DIR="$HOME/.local/state/rootbuddy/gh"
          mkdir -p "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$GH_CONFIG_DIR"

          # The human's git and Nix config stays available; the human's gh
          # session does not (log in inside if a recovery task needs it).
          export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
          export NIX_USER_CONF_FILES="$HOME/.config/nix/nix.conf"
          unset SSH_AUTH_SOCK

          # The system scope makes only loopback reachable; the sudo wrapper
          # and the system tools live below the rig's own tool root.
          export PATH="${sudoWrapper}/bin:/run/current-system/sw/bin:/run/wrappers/bin:$PATH"

          case "''${TERM:-}" in
            "" | dumb) export TERM=xterm-256color ;;
          esac

          # Fail closed if the scoped mount did not actually hide the real
          # session bus or keyring. The human-only no-scope path does not set
          # this flag; it deliberately uses the real session.
          if [ "''${ROOTBUDDY_FILTERED_BUS:-0}" = 1 ]; then
            for path in ${runtimeDir}/bus ${runtimeDir}/keyring ${humanHome}/.local/share/keyrings; do
              if [ -r "$path" ]; then
                echo "rootbuddy: keyring isolation check failed: $path is visible" >&2
                echo "rootbuddy: refusing to start; use ROOTBUDDY_NO_SCOPE=1 only as the human" >&2
                exit 1
              fi
            done
            if [ ! -S ${runtimeDir}/rootbuddy/bus ]; then
              echo "rootbuddy: filtered D-Bus proxy socket is missing" >&2
              echo "rootbuddy: refusing to start; use ROOTBUDDY_NO_SCOPE=1 only as the human" >&2
              exit 1
            fi
          fi

          # The system scope is the filter; this is the only allowed egress.
          # The bypass is a human decision (ROOTBUDDY_NO_SCOPE=1).
          if [ "''${ROOTBUDDY_NO_SCOPE:-0}" != 1 ]; then
            export HTTP_PROXY=http://127.0.0.1:${toString proxyPort}
            export HTTPS_PROXY="$HTTP_PROXY"
            export NO_PROXY=127.0.0.1,localhost,::1
            export http_proxy="$HTTP_PROXY"
            export https_proxy="$HTTPS_PROXY"
            export no_proxy="$NO_PROXY"
          fi

          # Start at the human's home, not the sunflake checkout. rootbuddy is
          # the user-session exception, not a repo-oriented buddy; the repo is
          # one `cd` away when a repair needs it.
          cd "$HOME"

          # Placement matters: `opencode --standalone` for the TUI and global
          # flags, but `opencode <subcommand> --standalone` for a subcommand.
          # Only the server-backed subcommands accept it; `serve`, `service`,
          # `mcp`, `debug` and friends reject it and are left alone. Without
          # this, auth/models/session attach to the host agent's managed
          # service on port 49375 and fail with "port already in use".
          if [ "$#" -eq 0 ]; then
            set -- --standalone
          else
            case "$1" in
              -*) set -- --standalone "$@" ;;
              run | api | auth | mini | models | reload | session | stats)
                cmd="$1"
                shift
                set -- "$cmd" --standalone "$@"
                ;;
            esac
          fi

          exec ${entrypoint}/bin/opencode "$@"
        '';
      };

      rootbuddy = pkgs.writeShellApplication {
        name = "rootbuddy";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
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

          # Help starts no agent and needs no password or snapshot.
          if [ "''${1:-}" = "--help" ] || [ "''${1:-}" = "-h" ]; then
            exec ${runner}/bin/rootbuddy-run "$@"
          fi

          cat >&2 <<'EOF'
          rootbuddy: user-space break-glass agent.
          Not sandboxed. Sudo commands ask for your password.
          The launch asks for your password too; the scoped network and keyring are filtered.
          EOF

          # Snapper's `-u` on create is userdata (KEY=VALUE), not the snapshot
          # user; passing `-u rootbuddy` made the command fail. The description
          # identifies the snapshot. A failed snapshot aborts the launch: the
          # snapshots are the recovery control. ROOTBUDDY_NO_SNAPSHOT=1 is the
          # explicit human override.
          if [ "''${ROOTBUDDY_NO_SNAPSHOT:-0}" != 1 ]; then
            if ! command -v snapper >/dev/null 2>&1; then
              echo "rootbuddy: snapper not found; refusing to launch without a snapshot" >&2
              echo "rootbuddy: set ROOTBUDDY_NO_SNAPSHOT=1 to launch anyway" >&2
              exit 1
            fi
            if ! snapper -c home create -d "before rootbuddy $(date -Iseconds)" -p >&2; then
              echo "rootbuddy: /home snapshot failed; refusing to launch without one" >&2
              echo "rootbuddy: set ROOTBUDDY_NO_SNAPSHOT=1 to launch anyway" >&2
              exit 1
            fi
            if ! snapper -c agents create -d "before rootbuddy $(date -Iseconds)" -p >&2; then
              echo "rootbuddy: /agents snapshot failed; refusing to launch without one" >&2
              echo "rootbuddy: set ROOTBUDDY_NO_SNAPSHOT=1 to launch anyway" >&2
              exit 1
            fi
          fi

          # A deliberate human bypass: no system scope, no network filter, no
          # proxy. Inside an existing scope it still cannot see the real bus;
          # only an outside user service/approval can reach it.
          if [ "''${ROOTBUDDY_NO_SCOPE:-0}" = 1 ]; then
            exec ${runner}/bin/rootbuddy-run "$@"
          fi

          # The proxies exist only for rootbuddy. Stop them when this session
          # exits, unless another rootbuddy service is still active. If the
          # system manager cannot be queried, leave them alone rather than
          # disrupting a concurrent session.
          # shellcheck disable=SC2329 # invoked by the EXIT trap
          cleanup_proxies() {
            if ! systemctl list-units --state=active --no-legend 'rootbuddy-*.service' >/dev/null 2>&1; then
              return 0
            fi
            if systemctl list-units --state=active --no-legend 'rootbuddy-*.service' 2>/dev/null | grep -q .; then
              return 0
            fi
            systemctl --user stop rootbuddy-dbus-proxy rootbuddy-proxy >/dev/null 2>&1 || true
          }
          trap cleanup_proxies EXIT

          # Reload user units and clear any previous start-limit before
          # starting the proxies. The network proxy is restarted so its
          # editable allowlist is picked up.
          systemctl --user daemon-reload >/dev/null 2>&1 || true
          systemctl --user reset-failed rootbuddy-proxy >/dev/null 2>&1 || true
          systemctl --user reset-failed rootbuddy-dbus-proxy >/dev/null 2>&1 || true
          if ! systemctl --user restart rootbuddy-proxy >/dev/null 2>&1; then
            echo "rootbuddy: could not start rootbuddy-proxy; the agent will have no network" >&2
          fi

          # Give the proxy a moment to create and bind the socket.
          wait_for_dbus_proxy() {
            for _ in 1 2 3 4 5 6 7 8 9 10; do
              if busctl --address="unix:path=${runtimeDir}/rootbuddy/bus" list >/dev/null 2>&1; then
                return 0
              fi
              sleep 0.25
            done
            return 1
          }

          # Give the agent a filtered session bus. User systemd uses its
          # private socket; notifications are allowed on this bus; Secret
          # Service is not. The real bus is hidden by the system scope below.
          if ! systemctl --user start rootbuddy-dbus-proxy >/dev/null 2>&1; then
            echo "rootbuddy: could not start the filtered D-Bus proxy; refusing to launch" >&2
            echo "rootbuddy: set ROOTBUDDY_NO_SCOPE=1 only as the human for a bypass" >&2
            exit 1
          fi
          if ! wait_for_dbus_proxy; then
            # The unit may still be running from a pre-rebuild generation with
            # an old ExecStart; restart once before refusing.
            systemctl --user restart rootbuddy-dbus-proxy >/dev/null 2>&1 || true
            if ! wait_for_dbus_proxy; then
              echo "rootbuddy: filtered D-Bus proxy not ready; refusing to launch" >&2
              echo "rootbuddy: set ROOTBUDDY_NO_SCOPE=1 only as the human for a bypass" >&2
              exit 1
            fi
          fi

          # Carry the user-session environment into the system service. The
          # system manager does not inherit it. DBUS_SESSION_BUS_ADDRESS is
          # replaced below with the filtered proxy socket.
          setenv=()
          for var in \
            TERM DISPLAY WAYLAND_DISPLAY XDG_RUNTIME_DIR \
            HYPRLAND_INSTANCE_SIGNATURE XDG_SESSION_TYPE XDG_CURRENT_DESKTOP LANG LC_ALL
          do
            if [ -n "''${!var:-}" ]; then
              setenv+=( "--setenv=$var=''${!var}" )
            fi
          done
          setenv+=( "--setenv=DBUS_SESSION_BUS_ADDRESS=unix:path=${runtimeDir}/rootbuddy/bus" )
          setenv+=( "--setenv=ROOTBUDDY_FILTERED_BUS=1" )

          # The launch is a human password prompt. The system scope is what
          # makes IPAddressDeny/Allow effective (a user scope does not enforce
          # them on this host), and User= keeps the agent as `user`.
          #
          # InaccessiblePaths hides the real session bus and the GNOME keyring
          # control/files from the agent's mount namespace. User systemd still
          # works through the filtered bus or its private socket; Secret
          # Service is not on the proxy allowlist.
          /run/wrappers/bin/sudo -k || true
          /run/wrappers/bin/sudo /run/current-system/sw/bin/systemd-run --system --pty --quiet --collect \
            --unit="rootbuddy-$(date +%s)" \
            -p User=${human} -p Group=users \
            -p SupplementaryGroups="wheel buddies video render input networkmanager" \
            -p IPAddressDeny=any \
            -p IPAddressAllow=127.0.0.1/32 -p IPAddressAllow=::1/128 \
            -p MemoryMax=75% -p CPUQuota=400% -p TasksMax=512 \
            -p InaccessiblePaths=${runtimeDir}/bus \
            -p InaccessiblePaths=-${runtimeDir}/keyring \
            -p InaccessiblePaths=-${humanHome}/.local/share/keyrings \
            -p InaccessiblePaths=-${runtimeDir}/gcr \
            -p InaccessiblePaths=-${runtimeDir}/gnupg \
            "''${setenv[@]}" \
            -- ${runner}/bin/rootbuddy-run "$@" || rc=$?
          exit "''${rc:-0}"
        '';
      };

      proxyConfig = pkgs.writeText "rootbuddy-proxy.conf" proxyConfigText;

      check = pkgs.runCommand "rootbuddy-launcher-check" { } ''
        grep -q -- 'systemd-run --system' ${lib.getExe rootbuddy}
        grep -q -- 'User=${human}' ${lib.getExe rootbuddy}
        grep -q -- 'SupplementaryGroups=' ${lib.getExe rootbuddy}
        grep -q -- 'IPAddressDeny=any' ${lib.getExe rootbuddy}
        grep -q -- 'IPAddressAllow=127.0.0.1/32' ${lib.getExe rootbuddy}
        grep -q -- 'MemoryMax=75%' ${lib.getExe rootbuddy}
        grep -q -- 'rootbuddy-proxy' ${lib.getExe rootbuddy}
        grep -q -- 'rootbuddy-dbus-proxy' ${lib.getExe rootbuddy}
        grep -q -- 'DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/rootbuddy/bus' ${lib.getExe rootbuddy}
        grep -q -- 'InaccessiblePaths=/run/user/1001/bus' ${lib.getExe rootbuddy}
        grep -q -- 'InaccessiblePaths=-/run/user/1001/keyring' ${lib.getExe rootbuddy}
        grep -q -- 'InaccessiblePaths=-/home/user/.local/share/keyrings' ${lib.getExe rootbuddy}
        grep -q -- 'ROOTBUDDY_FILTERED_BUS=1' ${lib.getExe rootbuddy}
        grep -q -- 'trap cleanup_proxies EXIT' ${lib.getExe rootbuddy}
        grep -q -- 'systemctl --user stop rootbuddy-dbus-proxy rootbuddy-proxy' ${lib.getExe rootbuddy}
        grep -q -- 'wait_for_dbus_proxy' ${lib.getExe rootbuddy}
        grep -q -- 'sleep 0.25' ${lib.getExe rootbuddy}
        grep -q -- 'snapper -c home create' ${lib.getExe rootbuddy}
        grep -q -- 'snapper -c agents create' ${lib.getExe rootbuddy}
        grep -q -- 'ROOTBUDDY_NO_SNAPSHOT' ${lib.getExe rootbuddy}
        grep -q -- 'refusing to launch' ${lib.getExe rootbuddy}
        ! grep -q -- 'create -d .* -u ' ${lib.getExe rootbuddy}
        ! grep -q -- 'systemd-run --user' ${lib.getExe rootbuddy}

        grep -q -- 'HTTPS_PROXY' ${lib.getExe runner}
        grep -q -- 'NO_PROXY' ${lib.getExe runner}
        grep -q -- 'cd "$HOME"' ${lib.getExe runner}
        ! grep -q -- 'repositories/sunflake' ${lib.getExe runner}
        grep -q -- '--standalone' ${lib.getExe runner}
        grep -q -- 'run | api | auth | mini | models | reload | session | stats)' ${lib.getExe runner}
        ! grep -q -- 'serve |' ${lib.getExe runner}
        grep -q -- 'keyring isolation check failed' ${lib.getExe runner}
        grep -q -- '-r "$path"' ${lib.getExe runner}
        grep -q -- 'ROOTBUDDY_FILTERED_BUS' ${lib.getExe runner}
        grep -q -- '${sudoWrapper}/bin' ${lib.getExe runner}

        grep -q -- '/run/wrappers/bin/sudo' ${lib.getExe sudoWrapper}
        grep -q -- 'SUDO_ASKPASS' ${lib.getExe sudoWrapper}
        grep -q -- 'zenity --password' ${lib.getExe askpass}

        grep -q -- 'Port ${toString proxyPort}' ${proxyConfig}
        grep -q -- 'FilterDefaultDeny Yes' ${proxyConfig}
        grep -q -- 'FilterType ere' ${proxyConfig}
        grep -q -- 'opencode' ${pkgs.writeText "rootbuddy-allow" proxyAllowlist}
        grep -q -- 'github' ${pkgs.writeText "rootbuddy-allow" proxyAllowlist}

        # Regression pins for the session-bus allowlist: only notifications.
        grep -q -- 'unix:path=%t/bus' ${./default.nix}
        grep -q -- '--filter' ${./default.nix}
        grep -q -- '--talk=org.freedesktop.Notifications' ${./default.nix}
        ! grep -q -- '--talk=org.freedesktop.secrets' ${./default.nix}
        ! grep -q -- '--talk=org.freedesktop.portal.Desktop' ${./default.nix}
        ! grep -q -- '--talk=org.freedesktop.systemd1' ${./default.nix}

        touch $out
      '';
    in
    {
      packages = {
        inherit rootbuddy;
        rootbuddy-run = runner;
        rootbuddy-sudo = sudoWrapper;
        rootbuddy-askpass = askpass;
      };

      checks.rootbuddy = check;
    };

  flake.nixosModules.rootbuddy = { pkgs, ... }: {
    key = "sunflake:rootbuddy";

    systemd.user.services.rootbuddy-proxy = {
      description = "rootbuddy's domain allowlisting proxy";

      # /etc/systemd/user is global. Do not auto-start this for every user:
      # the buddy account also runs a user manager, and a default.target want
      # let it grab 127.0.0.1:18889 first, so the human's proxy could not bind.
      # The rootbuddy command starts it on demand; the condition keeps other
      # users from starting it manually.
      unitConfig.ConditionUser = human;

      serviceConfig = {
        ExecStart = "${pkgs.tinyproxy}/bin/tinyproxy -d -c ${pkgs.writeText "rootbuddy-proxy.conf" proxyConfigText}";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };

    systemd.user.services.rootbuddy-dbus-proxy = {
      description = "rootbuddy's filtered session D-Bus";

      # Another global user unit. Only the human may use it, and rootbuddy
      # starts it on demand. It gives the scoped agent a bus where
      # notifications work but Secret Service does not. User systemd uses its
      # private socket, so it does not need to be on this allowlist.
      unitConfig = {
        ConditionUser = human;
        After = [ "dbus.service" ];
        ConditionPathIsSocket = [ "%t/bus" ];
      };

      serviceConfig = {
        RuntimeDirectory = "rootbuddy";
        RuntimeDirectoryMode = "0700";
        UMask = "0077";
        ExecStart = "${pkgs.xdg-dbus-proxy}/bin/xdg-dbus-proxy unix:path=%t/bus %t/rootbuddy/bus --filter --talk=org.freedesktop.Notifications";
        Restart = "on-failure";
        RestartSec = 2;
        NoNewPrivileges = true;
        RestrictAddressFamilies = [ "AF_UNIX" ];
      };
    };

    # Create the editable allowlist once; do not overwrite later edits. The
    # file is root-owned, so the agent cannot widen its own egress.
    system.activationScripts.rootbuddyProxyAllow = ''
      install -d -m 0755 /etc/rootbuddy
      if [ ! -e ${proxyAllowlistFile} ]; then
        printf '%s\n' ${pkgs.lib.escapeShellArg proxyAllowlist} > ${proxyAllowlistFile}
        chmod 0644 ${proxyAllowlistFile}
      fi
    '';

    environment.systemPackages = [
      self.packages.${pkgs.stdenv.hostPlatform.system}.rootbuddy
    ];
  };
}
