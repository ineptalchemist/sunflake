# Communications and privacy apps (Proton suite, Signal, Element).
#
# Caveat: the Proton entries are Flathub community builds, not Flathub-verified,
# and the VPN listing says outright that it is not an official Proton app.
{
  packages = [
    "me.proton.Mail"
    "me.proton.Pass"
    "com.protonvpn.www"
    "org.signal.Signal"
    "im.riot.Riot"
  ];

  overrides = {
    # Proton Pass's manifest asks for the X11 socket for arboard (clipboard)
    # even though Electron renders on Wayland. Without it, copying credentials
    # fails. App overrides win over `global`, so this re-adds x11 for Pass alone.
    "me.proton.Pass".Context.sockets = [
      "wayland"
      "x11"
    ];

    # Signal's Flatpak wrapper does not force the Wayland backend, and its
    # manifest asks for fallback-x11 for calls and screen sharing.
    "org.signal.Signal".Context.sockets = [
      "wayland"
      "x11"
    ];

    # Element's manifest requires X11, and its wrapper only enables Wayland when
    # the socket is present. Electron's safeStorage also needs Secret Service to
    # reach the host keyring (still requires one-time
    # `flatpak run im.riot.Riot --password-store=gnome-libsecret` if not set).
    "im.riot.Riot" = {
      Context.sockets = [
        "wayland"
        "x11"
      ];
      "Session Bus Policy" = {
        "org.freedesktop.secrets" = "talk";
      };
    };
  };
}
