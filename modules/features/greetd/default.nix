# Display manager: greetd + ReGreet, under cage. `programs.regreet` does the
# wiring — enables greetd, points its default_session at cage + ReGreet, and
# enables accounts-daemon for the user list.
#
# The session list shows both `Hyprland` and `Hyprland (uwsm-managed)`: the
# hyprland package advertises both sessions and `withUWSM` does not prune the
# list, it only installs uwsm. Pick the uwsm-managed one — plain `Hyprland`
# starts the compositor without UWSM, so graphical-session.target never comes
# up and the shell, polkit agent and clipboard history all stay down. It is also
# the fallback worth knowing about when UWSM itself is what's broken.
{ ... }: {
  flake.nixosModules.greetd = { ... }: {
    key = "sunflake:greetd";

    programs.regreet.enable = true;
  };
}
