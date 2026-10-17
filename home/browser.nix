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
{
  imports = [ inputs.zen-browser.homeModules.default ];

  # `setAsDefaultBrowser` below only *fills* the associations; it does not switch
  # the file on. `xdg.mimeApps.enable` defaults to false and nothing else in this
  # tree sets it, so without this line no `mimeapps.list` is written and the
  # system default browser is silently not set.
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
      # `fixedExtid` keeps each extension's real AMO id; without it the wrapper
      # rewrites the manifest to a synthetic `nixos@<name>`. Home Manager
      # installs these by policy (`force_installed`), which is also what makes
      # the repacked, unsigned XPIs load at all.
      #
      # To bump one, take `file.url` and `file.hash` from:
      #   curl -s 'https://addons.mozilla.org/api/v5/addons/addon/<slug>/versions/?page_size=1'
      # (`file.hash` is hex; `sha256` accepts it as-is.)
      extensions.packages = [
        (pkgs.fetchFirefoxAddon {
          name = "ublock-origin";
          fixedExtid = "uBlock0@raymondhill.net";
          url = "https://addons.mozilla.org/firefox/downloads/file/5034826/ublock_origin-1.75.0.xpi";
          sha256 = "5b74415860456370644bd80f16125e865b0e6c356bb5dfcfb84069967eaa5287";
        })
        (pkgs.fetchFirefoxAddon {
          name = "darkreader";
          fixedExtid = "addon@darkreader.org";
          url = "https://addons.mozilla.org/firefox/downloads/file/5055786/darkreader-4.9.133.xpi";
          sha256 = "eb06c5096d761616c7f1d954c11524ca4bff4fe7229044dc1fce288a8c0853ab";
        })
        (pkgs.fetchFirefoxAddon {
          name = "vimium";
          fixedExtid = "{d7742d87-e61d-4b78-b8a1-b469842139fa}";
          url = "https://addons.mozilla.org/firefox/downloads/file/4717567/vimium_ff-2.4.2.xpi";
          sha256 = "131e2a67580e7ae9125ab19781159e61409fac47b441fc2782aab76396ead196";
        })
        (pkgs.fetchFirefoxAddon {
          name = "proton-pass";
          fixedExtid = "78272b6fa58f4a1abaac99321d503a20@proton.me";
          url = "https://addons.mozilla.org/firefox/downloads/file/5055526/proton_pass-1.41.1.xpi";
          sha256 = "f67c5836e5eff3f82ac38e03a7b27d30b84dbb5246f74bb21b8b5bb15d3cd936";
        })
      ];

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
