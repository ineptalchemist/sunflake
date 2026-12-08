# `sunflake-flatpak` — inspect drift between live Flatpak state and Nix, and
# export hand-installed apps / Flatseal overrides as Nix snippets.
{ pkgs }:
pkgs.writers.writePython3Bin "sunflake-flatpak"
  {
    flakeIgnore = [
      "E501"
      "W503"
    ];
  }
  ''
    import argparse
    import configparser
    import json
    import os
    import shutil
    import subprocess
    import sys
    from pathlib import Path

    DEFAULT_DECLARED = Path("/etc/sunflake/flatpak-declared.json")
    LIST_SEMICOLON_KEYS = {
        "shared",
        "sockets",
        "devices",
        "features",
        "filesystems",
        "persistent",
        "unset-environment",
    }


    def load_declared(path: Path) -> dict:
        if not path.exists():
            print(
                f"error: declared manifest not found at {path}",
                file=sys.stderr,
            )
            sys.exit(1)
        return json.loads(path.read_text(encoding="utf-8"))


    def run_flatpak_list(scope: str, apps_only: bool) -> dict[str, dict]:
        flatpak_bin = shutil.which("flatpak")
        if flatpak_bin is None:
            return {}
        cmd = [
            flatpak_bin,
            "list",
            f"--{scope}",
            "--columns=application,origin,branch,commit",
        ]
        if apps_only:
            cmd.append("--app")
        proc = subprocess.run(cmd, capture_output=True, text=True)
        if proc.returncode != 0:
            return {}
        items: dict[str, dict] = {}
        for line in proc.stdout.splitlines():
            line = line.strip()
            if not line:
                continue
            parts = line.split("\t")
            app_id = parts[0].strip()
            origin = parts[1].strip() if len(parts) > 1 else ""
            branch = parts[2].strip() if len(parts) > 2 else ""
            commit = parts[3].strip() if len(parts) > 3 else ""
            items[app_id] = {
                "appId": app_id,
                "origin": origin,
                "branch": branch,
                "commit": commit,
                "scope": scope,
            }
        return items


    def parse_override_ini(path: Path) -> dict[str, dict]:
        if not path.exists():
            return {}
        cp = configparser.RawConfigParser(strict=False)
        cp.optionxform = str
        cp.read(path, encoding="utf-8")
        result: dict[str, dict] = {}
        for section in cp.sections():
            sec_dict: dict[str, object] = {}
            for key, raw_val in cp.items(section):
                if key in LIST_SEMICOLON_KEYS:
                    vals = [v for v in raw_val.split(";") if v != ""]
                    sec_dict[key] = vals
                else:
                    sec_dict[key] = raw_val
            if sec_dict:
                result[section] = sec_dict
        return result


    def scan_overrides(override_dir: Path) -> dict[str, dict]:
        if not override_dir.exists():
            return {}
        out: dict[str, dict] = {}
        for entry in sorted(override_dir.iterdir()):
            if entry.is_file():
                parsed = parse_override_ini(entry)
                if parsed:
                    out[entry.name] = parsed
        return out


    def compute_status(
        declared: dict,
        system_dir: Path,
        user_dir: Path,
    ) -> dict:
        declared_pkgs = {
            p["appId"]: p for p in declared.get("packages", [])
        }
        declared_overrides = declared.get("overrides", {})

        sys_all = run_flatpak_list("system", apps_only=False)
        sys_apps = run_flatpak_list("system", apps_only=True)
        user_apps = run_flatpak_list("user", apps_only=True)

        in_sync = []
        missing = []
        for app_id, meta in declared_pkgs.items():
            if app_id in sys_all:
                in_sync.append(app_id)
            else:
                missing.append(meta)

        unmanaged_system = [
            info
            for app_id, info in sorted(sys_apps.items())
            if app_id not in declared_pkgs
        ]
        unmanaged_user = [
            info
            for app_id, info in sorted(user_apps.items())
            if app_id not in declared_pkgs
        ]

        user_overrides = scan_overrides(user_dir / "overrides")
        sys_overrides = scan_overrides(system_dir / "overrides")

        override_drift = {}
        for app_id, ov in user_overrides.items():
            override_drift[app_id] = {
                "scope": "user",
                "local": ov,
                "declared": declared_overrides.get(app_id, {}),
            }
        for app_id, ov in sys_overrides.items():
            if app_id not in declared_overrides:
                override_drift[f"{app_id} (system)"] = {
                    "scope": "system",
                    "local": ov,
                    "declared": {},
                }

        return {
            "in_sync": sorted(in_sync),
            "missing": missing,
            "unmanaged_system": unmanaged_system,
            "unmanaged_user": unmanaged_user,
            "override_drift": override_drift,
        }


    def cmd_status(args: argparse.Namespace) -> int:
        declared = load_declared(args.declared)
        status = compute_status(declared, args.system_dir, args.user_dir)

        if args.json:
            print(json.dumps(status, indent=2))
            return 0

        print(f"In sync ({len(status['in_sync'])}):")
        for app_id in status["in_sync"]:
            print(f"  ✓ {app_id}")

        if status["missing"]:
            print(f"\nMissing declared ({len(status['missing'])}):")
            for item in status["missing"]:
                print(f"  ! {item['appId']} (run `sunflake-flatpak reconcile`)")

        if status["unmanaged_system"]:
            print(f"\nUnmanaged system apps ({len(status['unmanaged_system'])}):")
            for item in status["unmanaged_system"]:
                print(f"  + {item['appId']} [{item['origin']}]")

        if status["unmanaged_user"]:
            print(f"\nUnmanaged user apps ({len(status['unmanaged_user'])}):")
            for item in status["unmanaged_user"]:
                print(f"  + {item['appId']} [{item['origin']}] (user)")

        if status["override_drift"]:
            print(f"\nLocal override drift ({len(status['override_drift'])}):")
            for name, info in status["override_drift"].items():
                sections = ", ".join(sorted(info["local"].keys()))
                print(f"  ~ {name} ({info['scope']}: {sections})")

        if not (
            status["missing"]
            or status["unmanaged_system"]
            or status["unmanaged_user"]
            or status["override_drift"]
        ):
            print("\nNo drift detected.")
        return 0


    def nix_quote(s: str) -> str:
        escaped = s.replace("\\", "\\\\").replace('"', '\\"')
        return f'"{escaped}"'


    def format_nix_value(val: object, indent: int) -> str:
        pad = " " * indent
        if isinstance(val, list):
            if not val:
                return "[ ]"
            lines = ["["]
            for item in val:
                lines.append(f"{pad}  {nix_quote(str(item))}")
            lines.append(f"{pad}]")
            return "\n".join(lines)
        if isinstance(val, dict):
            if not val:
                return "{ }"
            lines = ["{"]
            for k, v in val.items():
                key_str = nix_quote(k) if not k.isidentifier() else k
                lines.append(f"{pad}  {key_str} = {format_nix_value(v, indent + 2)};")
            lines.append(f"{pad}}}")
            return "\n".join(lines)
        return nix_quote(str(val))


    def cmd_export(args: argparse.Namespace) -> int:
        app_id = args.app_id
        sys_all = run_flatpak_list("system", apps_only=False)
        user_all = run_flatpak_list("user", apps_only=False)

        info = sys_all.get(app_id) or user_all.get(app_id)
        if info is None:
            print(
                f"error: {app_id} is not installed in --system or --user",
                file=sys.stderr,
            )
            return 1

        if info["scope"] == "user":
            print(
                f"# Note: {app_id} is currently installed in --user. After adding it to\n"
                f"# Nix and running `rebuild sys`, remove the user copy with:\n"
                f"#   flatpak uninstall --user {app_id}\n"
            )

        origin = info["origin"] or "flathub"
        if args.pinned:
            pkg_expr = (
                "{\n"
                f"  appId = {nix_quote(app_id)};\n"
                f"  origin = {nix_quote(origin)};\n"
                f"  commit = {nix_quote(info['commit'])};\n"
                "}"
            )
        elif origin != "flathub":
            pkg_expr = (
                "{\n"
                f"  appId = {nix_quote(app_id)};\n"
                f"  origin = {nix_quote(origin)};\n"
                "}"
            )
        else:
            pkg_expr = nix_quote(app_id)

        print("# Add to `packages` in a profile or `sunflake.flatpak.extraPackages`:")
        print(pkg_expr)

        user_ov = parse_override_ini(args.user_dir / "overrides" / app_id)
        sys_ov = parse_override_ini(args.system_dir / "overrides" / app_id)
        merged_ov = {**sys_ov, **user_ov}

        if merged_ov:
            print("\n# Add to `overrides` or `sunflake.flatpak.extraOverrides`:")
            print(f"{nix_quote(app_id)} = {format_nix_value(merged_ov, 0)};")

        return 0


    def cmd_reconcile(_args: argparse.Namespace) -> int:
        sudo_bin = shutil.which("sudo") if os.geteuid() != 0 else None
        if sudo_bin:
            cmd = [sudo_bin, "systemctl", "start", "flatpak-managed-install"]
        else:
            cmd = ["systemctl", "start", "flatpak-managed-install"]
        return subprocess.run(cmd).returncode


    def main() -> int:
        default_user_dir = (
            Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local" / "share"))
            / "flatpak"
        )
        parser = argparse.ArgumentParser(
            prog="sunflake-flatpak",
            description="Inspect Flatpak drift against sunflake and export Nix snippets.",
        )
        parser.add_argument(
            "--declared",
            type=Path,
            default=DEFAULT_DECLARED,
            help="Path to flatpak-declared.json",
        )
        parser.add_argument(
            "--system-dir",
            type=Path,
            default=Path("/var/lib/flatpak"),
            help="System flatpak directory",
        )
        parser.add_argument(
            "--user-dir",
            type=Path,
            default=default_user_dir,
            help="User flatpak directory",
        )

        sub = parser.add_subparsers(dest="command")
        p_status = sub.add_parser("status", help="Show drift vs Nix declaration")
        p_status.add_argument("--json", action="store_true", help="Emit JSON")

        p_export = sub.add_parser(
            "export",
            aliases=["promote"],
            help="Print Nix snippet for an installed Flatpak and its overrides",
        )
        p_export.add_argument("app_id", help="Flatpak application ID")
        p_export.add_argument(
            "--pinned",
            action="store_true",
            help="Include the currently installed commit hash",
        )

        sub.add_parser(
            "reconcile",
            help="Run flatpak-managed-install to restore missing declared apps",
        )

        args = parser.parse_args()
        if args.command in (None, "status"):
            if not hasattr(args, "json"):
                args.json = False
            return cmd_status(args)
        if args.command in ("export", "promote"):
            return cmd_export(args)
        if args.command == "reconcile":
            return cmd_reconcile(args)
        return 1


    if __name__ == "__main__":
        sys.exit(main())
  ''
