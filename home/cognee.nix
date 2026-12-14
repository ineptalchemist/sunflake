# cognee: the shared memory server for agent harnesses (Hermes, Albedo, ...).
#
# The program comes from the runtime venv Hermes's cognee plugin installs
# imperatively (~/.cognee-plugin/hermes/runtime/venv, `hermes cognee install-runtime`),
# not from Nix: it is a Python environment the plugin owns and upgrades, so the
# service points at it and skips itself when it is absent. Data lives under
# ~/.cognee, one writer (this server), shared by every harness that connects.
#
# Standing rather than on-demand: the plugin's own server runs in agent mode and
# exits when idle, which leaves the other harnesses without memory. A later
# change may make this socket-activated; for now it simply stays up.
{ pkgs, ... }:
let
  runtime = "%h/.cognee-plugin/hermes/runtime/venv";
in
{
  systemd.user.services.cognee = {
    Unit = {
      Description = "cognee memory server (shared across agent harnesses)";
      After = [ "network.target" ];
    };
    Service = {
      Type = "simple";
      WorkingDirectory = "%h/.cognee-plugin/hermes";
      # The runtime is installed outside Nix; without it there is nothing to run.
      ExecCondition = "${pkgs.coreutils}/bin/test -x ${runtime}/bin/python";
      ExecStart = "${runtime}/bin/python -m uvicorn cognee.api.client:app --host 127.0.0.1 --port 8011";
      Restart = "on-failure";
      RestartSec = 5;

      # manylinux wheels in the venv dlopen libstdc++, which nix-ld does not
      # provide inside a Nix python process.
      Environment = [
        "LD_LIBRARY_PATH=${pkgs.stdenv.cc.cc.lib}/lib"
        "HTTP_API_PORT=8011"
        "DATA_ROOT_DIRECTORY=%h/.cognee/data"
        "SYSTEM_ROOT_DIRECTORY=%h/.cognee/system"
        "CACHE_ROOT_DIRECTORY=%h/.cognee/cache"
        "COGNEE_ENV_FILE=%h/.cognee-plugin/hermes/cognee-server.env"
        "COGNEE_AGENT_MODE=false"
        "CACHING=true"
        "AUTO_FEEDBACK=true"
        "LLM_INSTRUCTOR_MODE=json_schema_mode"
        "DEFAULT_USER_EMAIL=default_user@example.com"
        "DEFAULT_USER_PASSWORD=default_password"
      ];
    };
    Install.WantedBy = [ "default.target" ];
  };
}
