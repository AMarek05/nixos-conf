---
name: forgejo
description: Interact with Adam's self-hosted Forgejo instance at git.amarek.pl using the pre-configured `fj` CLI wrapper (repos, issues, pull requests, releases). Use whenever working with git.amarek.pl or creating/reviewing PRs and issues.
---

# Forgejo (`fj`) Workflow for `git.amarek.pl`

`fj` on `PATH` is a NixOS wrapper around `forgejo-cli` that automatically targets `https://git.amarek.pl` and syncs the SOPS-managed token. Do not use `gh`.

## Common Commands

- **Verify auth / identity:**
  ```bash
  fj auth list
  fj whoami
  ```
- **Repositories:**
  ```bash
  fj repo list
  fj repo view amarek/nixos-conf
  git clone git@amarek.pl:amarek/nixos-conf.git
  ```
- **Pull requests:**
  ```bash
  fj pr list --repo amarek/nixos-conf
  fj pr view <id> --repo amarek/nixos-conf
  fj pr create "<title>" --body "<summary>" --head <branch> --base main --repo amarek/nixos-conf
  ```
  *(Note: `fj pr diff` does not exist — use `git diff origin/main...HEAD` locally.)*
- **Issues:**
  ```bash
  fj issue list --repo amarek/nixos-conf
  fj issue view <id> --repo amarek/nixos-conf
  fj issue create "<title>" --body "<details>" --repo amarek/nixos-conf
  ```

## Rules

- On `amarek/nixos-conf`, always commit on a feature branch and open a PR; never push directly to `main`.
- Do not pass raw tokens on the command line or inspect `/run/secrets/`.
