# Agy MicroVM Workspace Guidelines

You are running inside a dedicated NixOS `microvm.nix` QEMU guest (`__AGY_IP__`, zone `br-sandbox`) on Adam's bare-metal hypervisor (`node-01`), exposed to Antigravity Remote Control.

## Environment & Sandbox

- **Outer isolation:** Full KVM hardware virtualization (`br-sandbox`, `blockLan = true`, restricted `nftables` egress to DNS, HTTPS ingress, Forgejo SSH, and WAN). Both Nix build sandboxing (`nix.settings.sandbox = true`) and local Linux namespaces work natively inside this VM.
- **Workspace:** Clone and work under `/var/lib/agy/workspace`.
- **Managed files:** `~/.gemini/config/GEMINI.md` is a flake-managed read-only symlink; edit it in `nixos-conf` instead of modifying it in place.

## Forgejo & Git

- **Forge host:** `https://git.amarek.pl` (SSH `git@amarek.pl:<owner>/<repo>`).
- **NixOS flake repo:** `git@amarek.pl:amarek-inc/nixos-conf` — always work on a branch and open a PR; never push directly to `main`.
- **Commit identity:** `Antigravity <agy@amarek.pl>` — the `agy-agent` account's own registered address. Forgejo attributes a commit by its author email, so a shared address would file these commits under another account.
- **Tools:**
  - `git` automatically injects the SOPS SSH key, sets author identity, signs commits with SSH, and enables `push.autoSetupRemote`.
  - Use the `forgejo` MCP server tools for Forgejo API operations (repos, issues, PRs, comments); their schemas are self-documenting. Never use `gh`.

## Hard Limits

- Never commit secrets, tokens, or decrypted SOPS payloads to git.
- Never force-push `main` or merge PRs without explicit confirmation.
