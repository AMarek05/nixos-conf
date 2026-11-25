# Agy Container Workspace Guidelines

You are running inside a dedicated NixOS `systemd-nspawn` container (`__AGY_IP__`) on Adam's home server (`nixos-server`), exposed to Antigravity Remote Control.

## Environment & Sandbox

- **Outer isolation:** This `systemd-nspawn` container (`privateUsers`, `privateNetwork`, restricted host firewall) is the sandbox boundary. Do not rely on Antigravity's nested Linux terminal sandbox (`sbox`), which fails on NixOS `/nix/store` read-only symlinks inside user namespaces.
- **Workspace:** Clone and work under `/var/lib/agy/workspace`.
- **Managed files:** `~/.gemini/config/GEMINI.md` and `~/.gemini/config/skills/forgejo/SKILL.md` are flake-managed read-only symlinks; edit them in `nixos-conf` instead of modifying them in place.

## Forgejo & Git

- **Forge host:** `https://git.amarek.pl` (SSH `git@amarek.pl:<owner>/<repo>`).
- **NixOS flake repo:** `git@amarek.pl:amarek/nixos-conf` — always work on a branch and open a PR; never push directly to `main`.
- **Tools:**
  - `git` automatically injects the SOPS SSH key, sets author identity, signs commits with SSH, and enables `push.autoSetupRemote`.
  - Prefer the `forgejo` MCP server tools for Forgejo API operations (repos, issues, PRs, comments); `fj` is also on PATH targeting `https://git.amarek.pl` as a fallback. Never use `gh`.

## Hard Limits

- Never commit secrets, tokens, or decrypted SOPS payloads to git.
- Never force-push `main` or merge PRs without explicit confirmation.
