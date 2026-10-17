# The Proton apps: Mail, Pass and VPN. User level — this is only packages, and
# the little they need from the system is in modules/features/proton.
#
# All three are free (`gpl3Only`/`gpl3Plus`), so core's `allowUnfreePredicate`
# stays as it is — unlike `proton-pass-cli`, which is the unfree one and is
# deliberately not here.
{ pkgs, ... }: {
  home.packages = with pkgs; [
    # Mail and Calendar, upstream's own Electron build — the package fetches
    # their `desktop-beta` .deb, so this is the beta channel, not a snapshot of
    # it. Its wrapper reads NIXOS_OZONE_WL, which the session layer sets, so it
    # comes up natively on Wayland.
    protonmail-desktop

    # Pass: the desktop app for the vault the browser extension already fills
    # (home/browser.nix). The two are separate releases and drift — this is
    # nixpkgs' 1.36.1 against the 1.41.1 pinned there — so expect the vault to
    # work across them rather than the versions to match.
    proton-pass

    # VPN. The GTK app; the binary is `protonvpn-app`, not `proton-vpn`. This is
    # the "local agent" build: a Rust agent inside the app drives NetworkManager
    # directly, so there is no daemon and no unit to enable — what it does need
    # is the NM OpenVPN plugin and the reverse-path filter, in
    # modules/features/proton, plus the `networkmanager` group both hosts
    # already put the account in.
    proton-vpn
  ];
}
