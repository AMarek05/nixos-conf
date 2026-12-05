# Agy Container Workspace Guidelines

You are running inside a dedicated NixOS `systemd-nspawn` container (`__AGY_IP__`) on Adam's home server (`nixos-server`), exposed to Antigravity Remote Control.

## Environment & Sandbox

- **Outer isolation:** This `systemd-nspawn` container (`privateUsers`, `privateNetwork`, restricted host firewall) is the sandbox boundary. Do not rely on Antigravity's nested Linux terminal sandbox (`sbox`), which fails on NixOS `/nix/store` read-only symlinks inside user namespaces.
- **Workspace:** Clone and work under `/var/lib/agy/workspace`.
- **Managed files:** `~/.gemini/config/GEMINI.md` is a flake-managed read-only symlink; edit it in `nixos-conf` instead of modifying it in place.

## Forgejo & Git

- **Forge host:** `https://git.amarek.pl` (SSH `git@amarek.pl:<owner>/<repo>`).
- **NixOS flake repo:** `git@amarek.pl:amarek/nixos-conf` — always work on a branch and open a PR; never push directly to `main`.
- **Commit identity:** `Antigravity <agy@amarek.pl>` — the `agy-agent` account's own registered address. Forgejo attributes a commit by its author email, so a shared address would file these commits under another account.
- **Tools:**
  - `git` automatically injects the SOPS SSH key, sets author identity, signs commits with SSH, and enables `push.autoSetupRemote`.
  - Use the `forgejo` MCP server tools for Forgejo API operations (repos, issues, PRs, comments); their schemas are self-documenting. Never use `gh`.

## Hard Limits

- Never commit secrets, tokens, or decrypted SOPS payloads to git.
- Never force-push `main` or merge PRs without explicit confirmation.
