# One host = one flake output. The attribute name must match the hostname you
# build with: `sudo nixos-rebuild switch --flake .#tower-amd-plain`.
{ self, inputs, ... }: {
  flake.nixosConfigurations.tower-amd-plain = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs; };
    modules = [
      # System baseline (hardware modules, boot, network, locale, nix).
      self.nixosModules.core

      # Declarative disk layout: turns `disko.devices` (./_disko.nix) into
      # fileSystems (no LUKS devices on this host).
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
      # fonts and session plumbing. The compositor and desktop shell get
      # built on top of this.
      self.nixosModules.graphical

      # The compositor itself (user configuration: home/hyprland.nix).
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
      # `buddy` launcher.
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

      # Android debugging: `adb`/`fastboot` on PATH. Device access comes from
      # systemd 258's uaccess tagging; the old `adbusers` group is gone.
      self.nixosModules.android

      # `rebuild` — system + home switches, and their launcher entries.
      self.nixosModules.rebuild

      # No LUKS and no vault on this host: the plain storage policy.
      self.nixosModules.storagePlain

      # `sunflake-auth`: one command that repairs the GitHub token Nix needs to
      # fetch the private flake inputs, in user and root nix.conf alike.
      self.nixosModules.auth

      # First-boot passwords: `tower-amd` has no sops file, so the installer
      # writes hashed entries to /var/lib/sunflake/initial-passwords and this
      # service applies them once the accounts exist. Never import it together
      # with `self.nixosModules.sops` — they disagree on `users.mutableUsers`.
      self.nixosModules.firstboot

      # Machine-specific configuration (GPU driver, hostname, user).
      self.nixosModules.towerAmdPlainConfiguration

      # Per-model quirks if ever needed:
      #   inputs.nixos-hardware.nixosModules.<model>
    ];
  };
}
