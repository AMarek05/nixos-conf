# Antigravity CLI Container Guest OS Configuration
# Runs `agy remote-control serve` inside an isolated systemd-nspawn container
# so sessions sync across the Google account via antigravity.google while
# accessing git.amarek.pl through the SOPS-backed git/fj wrappers.
{
  pkgs,
  config,
  inputs,
  lib,
  myIp,
  ...
}:
let
  user = "agy";
  stateDir = "/var/lib/${user}";

  # TODO(secrets-split): Once per-container SOPS keys/files are provisioned
  # (see docs/secrets-split or .sops.yaml plan), switch both secrets below to
  # `${inputs.self}/secrets/agy.yaml` with dedicated `agy-ssh-key` / `agy-fj-auth`.
  agentSecrets = "${inputs.self}/secrets/agent.yaml";
  servSecrets = "${inputs.self}/secrets/serv.yaml";

  geminiMd = pkgs.writeText "GEMINI.md" (
    builtins.replaceStrings [ "__AGY_IP__" ] [ myIp ] (builtins.readFile ./GEMINI.md)
  );

  forgejoSkill = pkgs.writeText "SKILL.md" (builtins.readFile ./forgejo-skill.md);
in
{
  imports = [
    lib.my.modules.gitWrapper
    lib.my.modules.fjWrapper
  ];

  systemd.settings.Manager.DefaultTimeoutStopSec = lib.mkForce "5s";

  nixpkgs.config.allowUnfreePredicate =
    pkg: builtins.elem (lib.getName pkg) [ "antigravity-cli" ];

  # ── SOPS ────────────────────────────────────────────────────────────────
  sops.age.sshKeyPaths = [ "/var/lib/sops-nix/age_key" ];

  sops.secrets."claw-ssh-key" = {
    sopsFile = agentSecrets;
    owner = user;
  };

  sops.secrets."fj-auth" = {
    sopsFile = servSecrets;
    owner = user;
  };

  # ── NixOS / Container Quirks ────────────────────────────────────────────
  # Nested Nix build sandboxing fails inside privateUsers systemd-nspawn.
  nix = {
    package = pkgs.lix;
    settings = {
      sandbox = false;
      trusted-users = [
        "root"
        user
      ];
    };
  };

  # Allow unpatched helper binaries or MCP servers spawned by agy.
  programs.nix-ld.enable = true;

  # Keep user D-Bus session (/run/user/<uid>/bus) alive headless for agy.
  users.users.${user}.linger = true;

  # ── State & Declarative Customizations ──────────────────────────────────
  systemd.tmpfiles.rules = [
    "d ${stateDir}/workspace 0750 ${user} ${user} - -"
    "d ${stateDir}/.gemini 0700 ${user} ${user} - -"
    "d ${stateDir}/.gemini/antigravity-cli 0700 ${user} ${user} - -"
    "d ${stateDir}/.gemini/config 0750 ${user} ${user} - -"
    "d ${stateDir}/.gemini/config/skills 0750 ${user} ${user} - -"
    "d ${stateDir}/.gemini/config/skills/forgejo 0750 ${user} ${user} - -"

    "L+ ${stateDir}/.gemini/config/GEMINI.md - ${user} ${user} - ${geminiMd}"
    "L+ ${stateDir}/.gemini/config/skills/forgejo/SKILL.md - ${user} ${user} - ${forgejoSkill}"
  ];

  # ── Antigravity Remote Control Daemon ───────────────────────────────────
  # First-boot bootstrap: `ssh agy@<ip>` and run `agy` once interactively to
  # complete Google OAuth sign-in. This unit then connects automatically.
  systemd.services.agy-remote-control =
    let
      userService = "user@${toString config.users.users.${user}.uid}.service";
    in
    {
      description = "Antigravity CLI Remote Control Daemon";
      wantedBy = [ "multi-user.target" ];
      after = [
        "network-online.target"
        userService
      ];
      wants = [
        "network-online.target"
        userService
      ];

    environment = {
      HOME = stateDir;
      XDG_CONFIG_HOME = "${stateDir}/.config";
      XDG_DATA_HOME = "${stateDir}/.local/share";
      XDG_CACHE_HOME = "${stateDir}/.cache";
      DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/${toString config.users.users.${user}.uid}/bus";
    };

    path = [
      config.services.git-wrapper.package
      config.services.fj-wrapper.package
      pkgs.antigravity-cli
      pkgs.bash
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.gnused
      pkgs.gawk
      pkgs.ripgrep
      pkgs.fd
      pkgs.jq
      pkgs.curl
      pkgs.openssh
      pkgs.python3
      pkgs.nodejs
      pkgs.lix
    ];

    serviceConfig = {
      Type = "simple";
      User = user;
      Group = user;
      WorkingDirectory = "${stateDir}/workspace";

      ExecStart = "${lib.getExe pkgs.antigravity-cli} remote-control serve";

      Restart = "on-failure";
      RestartSec = "30s";
      StartLimitIntervalSec = 0;
      TimeoutStopSec = "30s";

      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = false;
      ReadWritePaths = [ stateDir ];
      PrivateTmp = true;
    };
  };

  environment.systemPackages = with pkgs; [
    antigravity-cli
    bash
    coreutils
    ripgrep
    fd
    jq
    curl
    gawk
    python3
    nodejs
    dbus
    lix
  ];

  time.timeZone = "Europe/Warsaw";
  system.stateVersion = "24.11";
}
