# The boot-prompt check's logic, as a function of the host configurations.
#
# Kept out of default.nix (and out of import-tree's way, by the `_` prefix) so
# _selftest.sh can evaluate it once per injected drift, with one host's
# configuration extended, and see the expected failure. The facts and the
# rationale are in docs/boot-prompt.md.
{
  pkgs,
  lib,
  hosts,
}:
let
  # A host whose boot can ask for a LUKS passphrase.
  luksHosts = lib.filterAttrs (_: cfg: cfg.boot.initrd.luks.devices != { }) hosts;

  # The drivers a PS/2 or USB keyboard needs before stage 2: the built-in
  # laptop keyboard (i8042 + atkbd) and a USB one (usbhid + hid_generic).
  keyboardModules = [
    "atkbd"
    "i8042"
    "usbhid"
    "hid_generic"
  ];

  factsFor =
    host: cfg:
    let
      keyMap = cfg.console.keyMap;
      # A keymap converted from XKB (console.useXkbConfig) is a store path,
      # not a name: there is no name to compare against.
      keyMapIsName = builtins.isString keyMap && !lib.hasPrefix builtins.storeDir keyMap;
      consoleParams = builtins.filter (p: lib.hasPrefix "console=" p) cfg.boot.kernelParams;
    in
    {
      inherit
        host
        cfg
        keyMap
        keyMapIsName
        consoleParams
        ;
      crypttab = cfg.boot.initrd.systemd.contents."/etc/crypttab".source or null;
      vconsole = cfg.boot.initrd.systemd.contents."/etc/vconsole.conf".source or null;
      generator = "${cfg.boot.initrd.systemd.package}/lib/systemd/system-generators/systemd-cryptsetup-generator";
      missingModules = builtins.filter (
        m: !builtins.elem m cfg.boot.initrd.availableKernelModules
      ) keyboardModules;
      hasVault = cfg.boot.initrd.luks.devices ? vault;
    };

  q = lib.escapeShellArg;

  # One shell block per host. Each drift is a `problem` line, never an early
  # exit, so one build reports every problem at once.
  hostBlock =
    f:
    let
      cfg = f.cfg;
    in
    ''
      # --- ${f.host}
      ${lib.optionalString (!cfg.boot.initrd.systemd.enable) ''
        problem ${q "${f.host}: stage 1 is not systemd's -- crypttab's noauto and this policy only work there"}
      ''}
      ${lib.optionalString cfg.boot.plymouth.enable ''
        problem ${q "${f.host}: Plymouth is enabled -- a graphical splash can hide or swallow the LUKS prompt. Verify the password agent in the initrd first (docs/boot-prompt.md), then update this check and the policy"}
      ''}
      ${lib.concatMapStrings
        (
          u:
          lib.optionalString (builtins.elem u cfg.boot.initrd.systemd.suppressedUnits) ''
            problem ${q "${f.host}: ${u} is suppressed in the initrd -- nothing would show the passphrase prompt"}
          ''
        )
        [
          "systemd-ask-password-console.path"
          "systemd-ask-password-console.service"
        ]
      }
      ${lib.optionalString (f.consoleParams != [ ] && lib.last f.consoleParams != "console=tty0") ''
        problem ${q "${f.host}: kernel params end in ${lib.concatStringsSep " " f.consoleParams}; /dev/console follows the last console=, so the prompt would move off the display (write console=tty0 last)"}
      ''}
      ${lib.optionalString (f.missingModules != [ ]) ''
        problem ${q "${f.host}: the initrd lacks ${lib.concatStringsSep ", " f.missingModules} -- a PS/2 or USB keyboard could not type the passphrase"}
      ''}
      ${lib.optionalString (f.vconsole == null) ''
        problem ${q "${f.host}: no /etc/vconsole.conf in the initrd -- systemd-vconsole-setup would run with systemd's compiled-in default layout, not console.keyMap"}
      ''}
      ${lib.optionalString (f.vconsole != null) ''
        got=$(${pkgs.gawk}/bin/awk -F= '$1 == "KEYMAP" { print $2 }' ${f.vconsole})
        if [ -z "''${got:-}" ]; then
          problem ${q "${f.host}: /etc/vconsole.conf in the initrd sets no KEYMAP"}
        fi
        ${lib.optionalString f.keyMapIsName ''
          want=${q f.keyMap}
          if [ "$got" != "$want" ]; then
            problem ${q "${f.host}: the initrd console keymap is '$got', console.keyMap is '$want' -- the passphrase would be typed in a layout the session does not use"}
          fi
          xkb=${q (cfg.services.xserver.xkb.layout or "")}
          if [ "$want" != "$xkb" ]; then
            problem ${q "${f.host}: console.keyMap '$want' differs from the XKB layout '$xkb' -- keep the boot prompt, the console and the session (home/hypr/hyprland/input.lua) on one layout, or document the exception here"}
          fi
          # The session's layout is Lua, not Nix, so it cannot be evaluated
          # here: assert the one line the prompt has to agree with.
          inputLua=${../../../home/hypr/hyprland/input.lua}
          sessionLayout=$(${pkgs.gnugrep}/bin/grep -E '^[[:space:]]*kb_layout[[:space:]]*=' "$inputLua" | ${pkgs.gnused}/bin/sed -E 's/.*=[[:space:]]*"([^"]*)".*/\1/')
          if [ "$want" != "$sessionLayout" ]; then
            problem ${q "${f.host}: console.keyMap '$want' differs from the session's kb_layout '$sessionLayout' (home/hypr/hyprland/input.lua) -- the passphrase and the login would use different layouts"}
          fi
        ''}
      ''}
      ${lib.optionalString (f.crypttab == null) ''
        problem ${q "${f.host}: has LUKS devices but no stage-1 /etc/crypttab"}
      ''}
      ${lib.optionalString (f.crypttab != null) ''
        work=$TMPDIR/${f.host}
        mkdir -p "$work/gen" "$work/runtime"
        if ! SYSTEMD_CRYPTTAB=${f.crypttab} RUNTIME_DIRECTORY="$work/runtime" ${f.generator} "$work/gen" "$work/gen" "$work/gen"; then
          problem ${q "${f.host}: systemd-cryptsetup-generator failed on the stage-1 crypttab"}
        fi

        svc=$work/gen/systemd-cryptsetup@cryptroot.service
        if [ ! -f "$svc" ]; then
          problem ${q "${f.host}: no systemd-cryptsetup@cryptroot.service was generated -- the root prompt would not exist"}
        else
          # The service's own timeout could kill the prompt while it waits for input.
          if ! ${pkgs.gnugrep}/bin/grep -qx 'TimeoutSec=infinity' "$svc"; then
            problem ${q "${f.host}: systemd-cryptsetup@cryptroot.service is not TimeoutSec=infinity -- a timeout would abort the prompt mid-passphrase"}
          fi
          # crypttab(5): timeout=0 waits indefinitely, tries=0 asks indefinitely.
          if ! ${pkgs.gnugrep}/bin/grep -q "attach 'cryptroot' .* '.*timeout=0.*'$" "$svc"; then
            problem ${q "${f.host}: cryptroot lost timeout=0 -- the passphrase prompt could time out"}
          fi
          if ! ${pkgs.gnugrep}/bin/grep -q "attach 'cryptroot' .* '.*tries=0.*'$" "$svc"; then
            problem ${q "${f.host}: cryptroot lost tries=0 -- a mistyped passphrase could exhaust the tries and strand the boot in a locked emergency shell"}
          fi
        fi

        # Waiting for /dev/mapper/cryptroot must not time out either (the
        # generator writes this drop-in for a boot-critical device).
        timeoutConf=$work/gen/dev-mapper-cryptroot.device.d/40-device-timeout.conf
        if ! ${pkgs.gnugrep}/bin/grep -qx 'JobTimeoutSec=infinity' "$timeoutConf" 2>/dev/null; then
          problem ${q "${f.host}: dev-mapper-cryptroot.device lost JobTimeoutSec=infinity -- the device wait could drop the boot to emergency"}
        fi

        ${lib.optionalString f.hasVault ''
          # The vault is defined so it can be started on demand, but
          # nothing at boot may pull it in.
          if [ -e "$work/gen/cryptsetup.target.requires/systemd-cryptsetup@vault.service" ] ||
             [ -e "$work/gen/cryptsetup.target.wants/systemd-cryptsetup@vault.service" ]; then
            problem ${q "${f.host}: cryptsetup.target pulls in systemd-cryptsetup@vault.service -- the vault would prompt at boot"}
          fi
        ''}
      ''}
    '';

  facts = lib.mapAttrsToList factsFor luksHosts;
in
{
  check = pkgs.runCommand "sunflake-luks-prompt-check" { } ''
    set -eu
    fail=0
    problem() { echo "error: $*" >&2; fail=1; }

    ${lib.optionalString (facts == [ ]) ''
      # No encrypted host: the check would pass vacuously if the LUKS hosts
      # were ever renamed or dropped.
      problem "no host has a boot.initrd.luks.devices entry -- the encrypted hosts disappeared (or were renamed), so this check asserts nothing"
    ''}
    ${lib.concatMapStringsSep "\n" hostBlock facts}

    if [ "$fail" -ne 0 ]; then
      echo "The boot-prompt policy is docs/boot-prompt.md: fix the host, or change the policy and this check together." >&2
      exit 1
    fi
    echo "luks-prompt: every encrypted host keeps a visible, correctly-keyed, un-timed-out prompt" >&2
    touch $out
  '';
}
