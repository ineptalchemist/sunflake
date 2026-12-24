# Body for `writeShellApplication` (modules/features/auth/default.nix). That
# wrapper supplies the shebang, `set -euo pipefail` and the runtime PATH
# (gh, git, nix, coreutils, sops), so they are not repeated here.

die() { printf 'sunflake-auth: %s\n' "$*" >&2; exit 1; }
info() { printf 'sunflake-auth: %s\n' "$*" >&2; }

# This is a host command: it needs the human's gh login and sops admin key, and
# it sudoes for the root half. Run as root, $HOME would be /root and the user's
# nix.conf would never be written.
if [ "$(id -u)" -eq 0 ]; then
  die "run as your normal user, not root — it needs your gh login and the sops admin key"
fi

# Holds the nix.conf bodies (which contain the token) until they are installed.
# A 0700 directory, removed on any exit, so a failed run — a wrong sudo
# password, a cancelled prompt — never leaves a token-bearing file in /tmp.
AUTH_TMP="$(mktemp -d)"
trap 'rm -rf "$AUTH_TMP"' EXIT

# The checkout that owns secrets/<host>.yaml. Mirrors `rebuild` so the command
# works from anywhere, including a desktop launcher whose cwd is $HOME.
find_repo() {
  if [ -n "${SUNFLAKE_DIR:-}" ]; then
    [ -f "$SUNFLAKE_DIR/flake.nix" ] \
      || die "SUNFLAKE_DIR=$SUNFLAKE_DIR is not a sunflake checkout"
    printf '%s\n' "${SUNFLAKE_DIR%/}"
    return
  fi
  local top
  if top="$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null)" \
    && [ -f "$top/flake.nix" ] && [ -f "$top/modules/home-manager.nix" ]; then
    printf '%s\n' "$top"
    return
  fi
  local d
  for d in \
    /agents/projects/sunflake \
    "$HOME/Projects/sunflake" \
    "$HOME/sunflake" \
    "$HOME/src/sunflake" \
    "$HOME/code/sunflake" \
    "$HOME/git/sunflake" \
    /etc/sunflake
  do
    if [ -f "$d/flake.nix" ] && [ -f "$d/modules/home-manager.nix" ]; then
      printf '%s\n' "${d%/}"
      return
    fi
  done
  die "no sunflake checkout found; set SUNFLAKE_DIR=/path/to/sunflake"
}

# $1 = a nix.conf path, $2 = output path. Writes $2 as $1 with its github.com
# `access-tokens` line replaced by the current $token, everything else intact.
merged_conf() {
  local file="$1" out="$2"
  if [ -f "$file" ]; then
    grep -vE '^[[:space:]]*access-tokens[[:space:]]*=[[:space:]]*github\.com=' "$file" > "$out" || true
  else
    : > "$out"
  fi
  printf 'access-tokens = github.com=%s\n' "$token" >> "$out"
}

# 1. Interactive gh/git: the keyring token and the credential helper. A failing
#    helper is a warning, not an abort — the nix repair below is independent.
if ! gh auth status >/dev/null 2>&1; then
  info "gh is not authenticated; starting 'gh auth login'"
  gh auth login
fi
gh auth setup-git \
  || info "WARNING: 'gh auth setup-git' failed; git pushes may need it (see modules/features/git)"

# 2. Pick the fetch token: a freshly supplied PAT > the sops PAT > the gh token.
REPO="$(find_repo)"
host="${SUNFLAKE_HOST:-$(uname -n)}"
sops_file="$REPO/secrets/$host.yaml"
admin_key="$HOME/.config/sops/age/keys.txt"

sops_token=""
if [ -f "$sops_file" ] && [ -f "$admin_key" ]; then
  sops_token="$(SOPS_AGE_KEY_FILE="$admin_key" sops --decrypt --extract '["github-nix-token"]' "$sops_file" 2>/dev/null || true)"
fi

if [ -n "${GITHUB_NIX_TOKEN:-}" ]; then
  token="$GITHUB_NIX_TOKEN"
  token_source="GITHUB_NIX_TOKEN"
elif [ -n "$sops_token" ]; then
  token="$sops_token"
  token_source="sops (read-only PAT)"
else
  token="$(gh auth token)"
  token_source="gh (bootstrap; no PAT in sops yet)"
fi
# A PAT pasted with a trailing newline would otherwise corrupt the nix.conf line.
token="$(printf '%s' "$token" | tr -d '[:space:]')"
[ -n "$token" ] || die "no GitHub token available (set GITHUB_NIX_TOKEN or run 'gh auth login')"

# 3. Persist a supplied PAT into sops so later runs and rebuilds reuse it.
if [ -n "${GITHUB_NIX_TOKEN:-}" ]; then
  if [ -f "$sops_file" ] && [ -f "$admin_key" ]; then
    if SOPS_AGE_KEY_FILE="$admin_key" sops set --input-type yaml "$sops_file" \
         '["github-nix-token"]' "\"$token\"" >/dev/null 2>&1; then
      info "stored the token in secrets/$host.yaml (git add it before rebuilding)"
    else
      info "WARNING: could not update sops; nix.conf is still written"
    fi
  else
    info "WARNING: sops file or admin key missing; not updating sops"
  fi
fi

# 4. Write both nix.conf files (0600), preserving unrelated settings.
#    user: `rebuild home`, `nix flake check`;  root: `sudo nixos-rebuild switch`.
install -d -m 700 "$HOME/.config/nix"
merged_conf "$HOME/.config/nix/nix.conf" "$AUTH_TMP/user.conf"
install -m 600 "$AUTH_TMP/user.conf" "$HOME/.config/nix/nix.conf"

if sudo test -f /root/.config/nix/nix.conf; then
  sudo cat /root/.config/nix/nix.conf \
    | grep -vE '^[[:space:]]*access-tokens[[:space:]]*=[[:space:]]*github\.com=' > "$AUTH_TMP/root.conf" || true
else
  : > "$AUTH_TMP/root.conf"
fi
printf 'access-tokens = github.com=%s\n' "$token" >> "$AUTH_TMP/root.conf"
sudo install -d -m 700 /root/.config/nix
sudo install -m 600 "$AUTH_TMP/root.conf" /root/.config/nix/nix.conf

# 4b. Orcus (uid 3001): the host/orchestrator account gets the same token in
#     its own 0600 nix.conf, so its private-input fetches work without
#     reading the human's home. Skipped where the account does not exist
#     (`server`); `install -d -o orcus` needs sudo, and /agents/orcus is
#     0700 orcus, so this only ever runs as the human (the script already
#     refuses root).
orcus_installed=0
if id orcus >/dev/null 2>&1; then
  sudo install -d -m 700 -o orcus -g orcus /agents/orcus
  sudo install -d -m 700 -o orcus -g orcus /agents/orcus/.config
  sudo install -d -m 700 -o orcus -g orcus /agents/orcus/.config/nix
  if sudo test -f /agents/orcus/.config/nix/nix.conf; then
    sudo cat /agents/orcus/.config/nix/nix.conf \
      | grep -vE '^[[:space:]]*access-tokens[[:space:]]*=[[:space:]]*github\.com=' > "$AUTH_TMP/orcus.conf" || true
  else
    : > "$AUTH_TMP/orcus.conf"
  fi
  printf 'access-tokens = github.com=%s\n' "$token" >> "$AUTH_TMP/orcus.conf"
  sudo install -m 600 -o orcus -g orcus "$AUTH_TMP/orcus.conf" /agents/orcus/.config/nix/nix.conf
  orcus_installed=1
fi

info "wrote the nix access-token from: $token_source"

# 5. Verify each account can fetch a private input.
fail=0
if nix flake metadata github:ineptalchemist/buddybox --no-write-lock-file >/dev/null 2>&1; then
  info "user: private fetch OK"
else
  info "user: private fetch FAILED"
  fail=1
fi
if sudo nix flake metadata github:ineptalchemist/buddybox --no-write-lock-file >/dev/null; then
  info "root: private fetch OK"
else
  info "root: private fetch FAILED"
  fail=1
fi
if [ "$orcus_installed" -eq 1 ]; then
  # -H so HOME is orcus's own, where its nix.conf lives.
  if sudo -H -u orcus nix flake metadata github:ineptalchemist/buddybox --no-write-lock-file >/dev/null; then
    info "orcus: private fetch OK"
  else
    info "orcus: private fetch FAILED"
    fail=1
  fi
fi

if [ "$fail" -ne 0 ]; then
  die "a token was rejected. If the PAT expired, create a new fine-grained PAT (Contents: read on the six repos) and rerun: GITHUB_NIX_TOKEN=<pat> sunflake-auth"
fi
info "done"
