# Core Flatpak storefront, sandbox management, and desktop theme integration.
{
  packages = [
    # Bazaar is the Flathub-first storefront; Warehouse stays native in
    # home/desktop.nix as the local manager.
    "io.github.kolunmi.Bazaar"
    # Flatseal audits and edits each app's sandbox permissions.
    "com.github.tchx84.Flatseal"
    # GTK3 theme matching home/desktop.nix's adw-gtk3-dark so GTK3 Flatpaks
    # do not fall back to stock light Adwaita.
    "org.gtk.Gtk3theme.adw-gtk3-dark"
  ];

  overrides = { };
}
