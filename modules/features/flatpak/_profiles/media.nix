# Daily media and knowledge-base apps (Obsidian, TIDAL Hi-Fi).
{
  packages = [
    "md.obsidian.Obsidian"
    "com.mastermindzh.tidal-hifi"
  ];

  overrides = {
    # Obsidian's wrapper enables Wayland when the socket exists; fallback keeps
    # it usable if Electron cannot take the Wayland path.
    "md.obsidian.Obsidian".Context.sockets = [
      "wayland"
      "fallback-x11"
    ];

    # TIDAL Hi-Fi's run script forces `--ozone-platform=wayland` whenever the
    # Wayland socket is present. Fallback only matters if it is not.
    "com.mastermindzh.tidal-hifi".Context.sockets = [
      "wayland"
      "fallback-x11"
    ];
  };
}
