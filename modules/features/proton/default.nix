# What the Proton VPN needs from the system. Mail and Pass are self-contained
# Flatpaks besides the session plumbing every graphical host already has.
#
# Proton VPN's GTK app (`com.protonvpn.www`, declared in
# modules/features/flatpak) is the "local agent" build. A Rust agent inside the
# app negotiates the tunnel and drives NetworkManager, so there is no system
# daemon and nothing to enable — but two things have to be right or a
# connection fails in ways that do not name their cause.
{ ... }: {
  flake.nixosModules.proton = { pkgs, ... }: {
    key = "sunflake:proton";

    # OpenVPN is one of the app's two protocols and NetworkManager no longer
    # ships the plugin: `enableDefaultPlugins` was removed and this list
    # defaults to empty, so the connection fails with a bare "an unexpected
    # error occurred". The app that needs it cannot declare it — a plugin has to
    # be in NM's own plugin directory, which a Flatpak cannot write — which is
    # why this is here and not in the app's own declaration. WireGuard needs no
    # plugin: its support is compiled into NetworkManager and its kernel module
    # is in-tree.
    networking.networkmanager.plugins = [ pkgs.networkmanager-openvpn ];

    # Packets arriving on the tunnel come from addresses the default route would
    # not send replies to, and strict reverse-path filtering drops them: the
    # connection reports success and then routes nothing. `"loose"` admits an
    # address reachable by *any* interface while still dropping one with no
    # route at all; `false`, which is what the NixOS forum thread on this reaches
    # for, is the blunter setting to fall back to if "loose" is not enough.
    networking.firewall.checkReversePath = "loose";

    # The kill-switch connection is created when the app starts, before anyone
    # could answer a polkit prompt, and NixOS's own NetworkManager module grants
    # `org.freedesktop.NetworkManager.*` to the `networkmanager` group for
    # exactly this. Both hosts already put the account in it (their
    # configuration.nix, "networkmanager: connections") — noted here because it
    # reads as unrelated and is not.
  };
}
