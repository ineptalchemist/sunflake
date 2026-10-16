# Bundle: a personal machine with a display — the foundation a compositor and
# a desktop shell get built on top of.
#
# A bundle is pure composition: it only imports other modules and never defines
# settings of its own, so it can be rearranged without surprises. Anything that
# is per-machine (GPU driver, VA-API, power) stays in the host's configuration.
{ self, ... }: {
  flake.nixosModules.graphical = {
    # flake-parts dedupes on `key`, so a host that imports this bundle and a
    # module inside it separately is still instantiated once.
    key = "sunflake:graphical";

    imports = with self.nixosModules; [
      graphics
      audio
      bluetooth
      fonts
      session
    ];
  };
}
