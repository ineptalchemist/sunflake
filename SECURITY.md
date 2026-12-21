# Security policy

sunflake is a personal NixOS configuration, currently pre-1.0. Security fixes
land on `main`; there are no tagged releases yet, so no released versions are
supported separately. Once releases exist, this file will name the supported
ones.

sunflake tracks a NixOS stable branch and aims to stay on a supported release:
NixOS 26.05 reaches end-of-life on 2026-12-31 and 26.11 is supported through
2027-06-30. The branch upgrade is tracked on the project board.

## Reporting a vulnerability

Report privately through GitHub: open the repository's **Security** tab and
choose **Report a vulnerability**
(<https://github.com/ineptalchemist/sunflake/security/advisories/new>). That
opens a thread only you and the maintainer can see. Please do not open a public
issue for a security problem.

Include what you found, where (file, host or module), how to reproduce it, and
what an attacker could do with it.

This is a single-maintainer project with no security team or service-level
promise: reports are acknowledged as soon as possible, and fixes go to `main`
once verified. Please allow time for a fix before disclosing publicly; credit is
given on request.

## Scope

In scope: this repository's Nix modules, default configuration, and the
policies they encode (secrets handling, sandboxing, account and boot
configuration). The install medium is its own repository
([`ineptalchemist/sunflake-installer`](https://github.com/ineptalchemist/sunflake-installer));
vulnerabilities in it are reported through that repository's Security tab.

Out of scope: vulnerabilities in NixOS, nixpkgs packages, flake inputs or
Flatpak apps — report those upstream (for NixOS, the security tracker at
<https://tracker.security.nixos.org/>). Hardening choices that are documented
and deliberate (for example Secure Boot being off) are not vulnerabilities.

## What the repository does not do

No telemetry. No plaintext secrets are committed: passwords in the tree are
sops-encrypted, and keys and tokens stay outside Git (see `plan/README.md`).
