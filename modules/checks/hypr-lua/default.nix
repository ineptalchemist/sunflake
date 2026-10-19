# The compositor's Lua tree is data, not Nix: nothing evaluates it, and a mistake
# in it first shows up as a desktop that comes back wrong. This check stands in
# for that — it parses every file, loads the whole tree the way Hyprland would
# (against a stub `hl`), and drives the gesture actions with fake windows.
#
# It lives in this repository, not in the sandbox's, because what it asserts is
# *this* repo's content: the tree's layout, the overrides in `home/hypr-vars.lua`
# and `home/hypr-user.lua`, and the gesture deltas. The sandbox's own check pins
# its argv and knows nothing about a consumer; content checks are the
# consumer's. (The conventions riglet has the ownership table.)
#
# Why a flake check rather than a script: `nix flake check` is part of the loop
# the sandboxed agent is allowed to run, and a gesture cannot be dispatched from
# there — so this is the only way an edit to one is validated before the human
# switches. What it cannot do is name a dispatcher that does not exist: the stub
# accepts anything, which is why the live `hyprctl eval` probes the riglet
# describes remain the other half of the pair.
{ inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
    in
    {
      # Hyprland embeds Lua 5.4; the interpreter here is only for the fixtures.
      checks.hypr-lua =
        pkgs.runCommand "hypr-lua-check"
          {
            nativeBuildInputs = [ pkgs.lua5_4 ];
          }
          ''
            set -eu

            work=$TMPDIR/work
            mkdir -p "$work/home/.config/caelestia"

            # Stage what Home Manager deploys. scheme/current.lua is deliberately
            # absent: it is the caelestia CLI's file, and its absence is what the
            # first pass exercises. The store copy is read-only, and the entry seeds
            # that file, so make the tree writable first.
            cp -r ${../../../home/hypr} "$work/home/.config/hypr"
            # install, not cp: these are store paths, so a bare `cp` would keep
            # the hash as the file's basename.
            install -m644 ${../../../home/hypr-vars.lua} "$work/home/.config/caelestia/hypr-vars.lua"
            install -m644 ${../../../home/hypr-user.lua} "$work/home/.config/caelestia/hypr-user.lua"
            chmod -R u+w "$work/home"

            echo "== parse every file =="
            find "$work/home/.config/hypr" -name '*.lua' -print0 | xargs -0 -n1 luac -p

            cd "$work/home/.config/hypr"

            echo "== load a fresh machine (the entry seeds the scheme) =="
            HOME="$work/home" lua ${./_tests/harness.lua}
            cmp scheme/current.lua scheme/default.lua

            echo "== load with a scheme file, then drive the gestures =="
            HOME="$work/home" lua ${./_tests/harness.lua}
            HOME="$work/home" lua ${./_tests/gesture-test.lua}

            touch $out
          '';
    };
}
