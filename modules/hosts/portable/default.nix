# One host = one flake output. Build with:
# `sudo nixos-rebuild switch --flake .#portable`.
{ self, inputs, ... }: {
  flake.nixosConfigurations.portable = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs; };
    modules = [
      self.nixosModules.core

      # Declarative disk layout: turns `disko.devices` (./_disko.nix) into
      # fileSystems, LUKS initrd entries and swap.
      inputs.disko.nixosModules.disko

      # fish + starship + direnv, system-side (Home Manager half:
      # home/shell.nix). Not part of the graphical layer — `server` imports it
      # too.
      self.nixosModules.shell

      # System-wide git config (/etc/gitconfig): delta as the pager, on every
      # account. The user layer (~/.gitconfig) stays writable for
      # `gh auth setup-git` and the identity — never declare it in Home Manager.
      self.nixosModules.git

      # Foundation for a machine with a display: graphics, audio, bluetooth,
      # fonts and session plumbing.
      self.nixosModules.graphical

      # Battery, backlight and power profiles — laptops only.
      self.nixosModules.power

      # The compositor (user configuration: home/hyprland.nix).
      self.nixosModules.hyprland

      # Screen recording: the setcap half of gpu-screen-recorder; keybinds are
      # in home/hypr/hyprland.lua and the CLI's gsr follows the pin.
      self.nixosModules.recording

      # Display manager: SDDM and its themed greeter, which launches the
      # session above. Replaces greetd + ReGreet.
      self.nixosModules.sddm

      # OpenCode, launched with this repo's rig as context.
      self.nixosModules.opencode

      # Ricebuddy: the harness in a bubblewrap sandbox, scoped to this repo.
      self.nixosModules.ricebuddy

      # rootbuddy: the user-space break-glass agent. Runs as `user`, outside
      # the sandbox, with snapshots and human-approved sudo.
      self.nixosModules.rootbuddy

      # Buddy: the shared Unix account that sandboxed rigs run as, and the
      # `buddy` launcher. Desktop hosts only — no account to attack over ssh.
      self.nixosModules.buddy

      # Orcus: the host/orchestrator account (uid 3001) — the `orcus`
      # launcher and `orcus-run`. Own home and token, no human session.
      self.nixosModules.orcus

      # srt-opencode: the same rig, under Anthropic's sandbox runtime. Opt-in;
      # ricebuddy remains the default sandboxed launcher.
      self.nixosModules.srt

      # The Proton VPN's system side: NetworkManager's OpenVPN plugin and the
      # reverse-path setting its routing needs (the app itself is a Flatpak,
      # declared in modules/features/flatpak).
      self.nixosModules.proton

      # Flatpak apps (declared in modules/features/flatpak), system-wide. A
      # second package manager, deliberately: see the README.
      self.nixosModules.flatpak

      # Podman: daemonless, rootless OCI containers + `docker` CLI shim.
      self.nixosModules.podman

      # Android debugging: `adb`/`fastboot` on PATH. Device access comes from
      # systemd 258's uaccess tagging; the old `adbusers` group is gone.
      self.nixosModules.android

      # `rebuild` — system + home switches, and their launcher entries.
      self.nixosModules.rebuild

      # Vault stays locked at boot (it carries only /data); shared policy.
      self.nixosModules.storage

      # Declarative secrets: the encrypted file in secrets/ plus the root-owned
      # age key. The account password hashes come from here.
      self.nixosModules.sops

      # `sunflake-auth`: one command that repairs the GitHub token Nix needs to
      # fetch the private flake inputs, in user and root nix.conf alike.
      self.nixosModules.auth

      self.nixosModules.portableConfiguration

      # nixos-hardware has NO LG profile — checked at rev 60a6244, there is no
      # lg/ or gram/ directory — so there is nothing model-specific to import
      # for an LG Gram. The only relevant entries are the generic ones:
      #   inputs.nixos-hardware.nixosModules.common-pc-ssd
      #   inputs.nixos-hardware.nixosModules.common-cpu-intel
      # LG extras (keyboard backlight, Fn keys) come from the kernel's own
      # `lg-laptop` module, which this kernel builds and which autoloads via
      # its WMI match; add `boot.kernelModules = [ "lg-laptop" ]` in
      # portableConfiguration only if it does not.
    ];
  };
}
