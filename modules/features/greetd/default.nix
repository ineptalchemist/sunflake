# Display manager: greetd + ReGreet, under cage. `programs.regreet` does the
# wiring — enables greetd, points its default_session at cage + ReGreet, and
# enables accounts-daemon for the user list.
#
# Trap: the session picker offers both `hyprland` and `hyprland-uwsm`. Pick the
# UWSM one — the plain session starts the compositor without UWSM, so
# graphical-session.target never comes up and the shell, polkit agent and
# clipboard history all stay down.
{ ... }: {
  flake.nixosModules.greetd = { ... }: {
    key = "sunflake:greetd";

    programs.regreet.enable = true;
  };
}
