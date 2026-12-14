# OpenCode on the host, wired to this repo's rig.
#
# The rig's entrypoint, not plain `opencode`: it launches the harness with a
# config generated from the rig, so the agent starts with the riglets in
# `riglets/` as context and with `bash` pre-allowed for exactly the tools the rig
# ships.
#
# No credentials are shipped, deliberately — a first run needs
# `opencode auth login` (or a local model).
{ self, ... }: {
  flake.nixosModules.opencode = { pkgs, ... }: {
    key = "sunflake:opencode";

    # OpenCode 2's terminal helper is an embedded generic glibc binary whose
    # interpreter is /lib64/ld-linux-x86-64.so.2. nix-ld supplies that loader
    # on NixOS. The buddybox sandbox gets its own bind in the ricebuddy module;
    # this covers the host agent, rootbuddy and srt-opencode, which run outside
    # that sandbox.
    programs.nix-ld.enable = true;

    # nix-ld supplies the loader, but not the C/C++ runtime libraries a
    # manylinux wheel dlopen()s at runtime. The cognee runtime venv
    # (~/.cognee-plugin, built by `hermes cognee install-runtime`) loads numpy,
    # onnxruntime and lancedb from wheels, and numpy fails on boot with
    # "libstdc++.so.6: cannot open shared object file" without these. stdenv.cc.cc
    # (libstdc++) plus zlib/zstd cover the common wheel dependencies.
    programs.nix-ld.libraries = with pkgs; [
      stdenv.cc.cc.lib
      zlib
      zstd
      openssl
      libxcrypt
    ];

    environment.systemPackages = [
      self.rigs.${pkgs.stdenv.hostPlatform.system}.sunflake-rig.entrypoint
    ];
  };
}
