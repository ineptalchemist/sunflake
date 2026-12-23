# Zen Browser, and everything about it that can be declared.
#
# Zen is not in nixpkgs — the init PR, NixOS/nixpkgs#363992, is still open — so
# it comes from a third-party flake (`inputs.zen-browser`, wired in flake.nix).
# That flake's home-manager module wraps nixpkgs' *own* Firefox module, so the
# options here are that module's: `settings` are prefs, `policies` are Firefox
# enterprise policies, `search` and `extensions` are the Firefox ones.
# Everything Zen-shaped (the presets, and later spaces/pins/keyboard shortcuts)
# is the flake's addition.
#
# Names worth knowing: the package and binary are `zen-beta` and the desktop
# entry is `zen-beta.desktop`. `beta` is Zen's *release channel*, not a
# prerelease — `twilight` is the nightly, and `twilight-official` upstream's.
#
# Updating is not the browser's job. The package lives at a read-only store
# path, so Firefox's updater cannot replace anything inside it, and the module
# therefore leaves `DisableAppUpdate` at its default (true). The update path is
# `nix flake update zen-browser`, then a home-generation switch — see the README.
{ inputs, pkgs, ... }:
let
  # Home Manager's `extensions.packages` copies each package's
  # `share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}` into the
  # profile's `extensions/` directory, and the module matches a package to an
  # extension by its `passthru.addonId`. So a package has to put a *packed* XPI
  # there, name it after the id inside it, and keep the AMO signature intact —
  # the layout rycee's `buildMozillaXpiAddon` produces, and what NUR's
  # `firefox-addons` set is built with.
  #
  # `pkgs.fetchFirefoxAddon` looks like the obvious tool and is the wrong one.
  # It unpacks the XPI, rewrites the manifest id, re-zips to `<id>.xpi` at the
  # package *root*, and so leaves `share/mozilla/…` absent: the profile's
  # `extensions` symlink then dangles, and the extensions silently never load.
  mkAddon =
    {
      name,
      addonId,
      url,
      sha256,
    }:
    pkgs.runCommand name
      {
        src = pkgs.fetchurl { inherit url sha256; };
        passthru.addonId = addonId;
        preferLocalBuild = true;
        allowSubstitutes = true;
      }
      ''
        dst="$out/share/mozilla/extensions/{ec8030f7-c20a-464f-9b0e-13a3a9e97384}"
        mkdir -p "$dst"
        install -m644 "$src" "$dst/${addonId}.xpi"
      '';
in
{
  imports = [ inputs.zen-browser.homeModules.default ];

  # `setAsDefaultBrowser` below only *fills* the associations; it does not switch
  # the file on. `home/desktop.nix` already enables `xdg.mimeApps` for the base
  # desktop; keep this here so the browser module is self-contained and the
  # browser entries still get a `mimeapps.list` even if imported alone.
  xdg.mimeApps.enable = true;

  programs.zen-browser = {
    enable = true;

    # Fills `xdg.mimeApps.defaultApplications` for http(s), mailto, html and the
    # rest, and sets `BROWSER` to `zen-beta.desktop`. Each association is
    # `mkDefault`, so a host can still name a different default.
    setAsDefaultBrowser = true;

    # `id = 0` is the default profile — the one Zen opens.
    profiles.default = {
      id = 0;

      # Extensions, pinned to an exact AMO release. The hash is of the file at
      # that URL, so a new upstream release is a hash mismatch rather than a
      # silent upgrade — the cost of pinning, and the reason to bump these.
      #
      # To bump one, take `file.url` and `file.hash` from:
      #   curl -s 'https://addons.mozilla.org/api/v5/addons/addon/<slug>/versions/?page_size=1'
      # (`file.hash` is hex; `sha256` accepts it as-is.)
      extensions.packages = [
        (mkAddon {
          name = "ublock-origin";
          addonId = "uBlock0@raymondhill.net";
          url = "https://addons.mozilla.org/firefox/downloads/file/5034826/ublock_origin-1.75.0.xpi";
          sha256 = "5b74415860456370644bd80f16125e865b0e6c356bb5dfcfb84069967eaa5287";
        })
        (mkAddon {
          name = "darkreader";
          addonId = "addon@darkreader.org";
          url = "https://addons.mozilla.org/firefox/downloads/file/5055786/darkreader-4.9.133.xpi";
          sha256 = "eb06c5096d761616c7f1d954c11524ca4bff4fe7229044dc1fce288a8c0853ab";
        })
        (mkAddon {
          name = "vimium";
          addonId = "{d7742d87-e61d-4b78-b8a1-b469842139fa}";
          url = "https://addons.mozilla.org/firefox/downloads/file/4717567/vimium_ff-2.4.2.xpi";
          sha256 = "131e2a67580e7ae9125ab19781159e61409fac47b441fc2782aab76396ead196";
        })
        (mkAddon {
          name = "proton-pass";
          addonId = "78272b6fa58f4a1abaac99321d503a20@proton.me";
          url = "https://addons.mozilla.org/firefox/downloads/file/5055526/proton_pass-1.41.1.xpi";
          sha256 = "f67c5836e5eff3f82ac38e03a7b27d30b84dbb5246f74bb21b8b5bb15d3cd936";
        })
      ];

      # Firefox treats an extension it finds in the profile on startup as
      # third-party and disables it until it is approved, once, per profile —
      # `extensions.packages` places these without vouching for them. `0` turns
      # that check off for every scope, so the four above are live from the
      # first run. This is the remedy Home Manager's own note suggests.
      settings."extensions.autoDisableScopes" = 0;

      # BetterZen — yokoffing/Betterfox's `zen/user.js`, pinned in the flake's
      # sources.json. Betterfox's prefs are applied as `mkDefault`, so any
      # `settings` entry below (or a change made in the browser) wins over them.
      presets.betterfox.enable = true;

      # Catppuccin, to match the shell. The preset also pins Zen's own
      # `zen.view.window.scheme` to the flavour: the upstream theme is gated on
      # `prefers-color-scheme`, which Zen's own dark mode does not flip, so
      # without that the theme never applies.
      presets.catppuccin = {
        enable = true;
        flavor = "Mocha";
        accent = "Mauve";
      };

      search = {
        # Firefox replaces `search.json.mozlz4` on every launch: Home Manager
        # installs a symlink and Firefox unlinks it and writes its own state in
        # its place, so the *next* switch finds a foreign file where its link was
        # and refuses to clobber it — which is how this was noticed, after Zen
        # had run once. `force` re-asserts the declared file instead, which is
        # what Home Manager's own note recommends for exactly this reason. The
        # cost is stated plainly there too: engines added from inside the browser
        # do not survive a switch.
        force = true;

        # Engines are keyed by *id*, not display name — 26.05 warns about the
        # old name form. `ddg` is DuckDuckGo.
        default = "ddg";

        # The nix lookups, as address-bar aliases. `urls` is a template plus
        # query params rather than one interpolated string, which is how Home
        # Manager's own example writes the first of these.
        engines = {
          nix-packages = {
            name = "Nix Packages";
            urls = [
              {
                template = "https://search.nixos.org/packages";
                params = [
                  {
                    name = "type";
                    value = "packages";
                  }
                  {
                    name = "query";
                    value = "{searchTerms}";
                  }
                ];
              }
            ];
            icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
            definedAliases = [ "@np" ];
          };

          nixos-options = {
            name = "NixOS Options";
            urls = [
              {
                template = "https://search.nixos.org/options";
                params = [
                  {
                    name = "type";
                    value = "options";
                  }
                  {
                    name = "query";
                    value = "{searchTerms}";
                  }
                ];
              }
            ];
            icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
            definedAliases = [ "@no" ];
          };

          nixos-wiki = {
            name = "NixOS Wiki";
            urls = [
              { template = "https://wiki.nixos.org/w/index.php?search={searchTerms}"; }
            ];
            iconMapObj."16" = "https://wiki.nixos.org/favicon.ico";
            definedAliases = [ "@nw" ];
          };

          noogle = {
            name = "noogle";
            urls = [
              { template = "https://noogle.dev/q?term={searchTerms}"; }
            ];
            iconMapObj."16" = "https://noogle.dev/favicon.ico";
            definedAliases = [ "@ng" ];
          };
        };
      };
    };
  };
}
