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

  agySecrets = "${inputs.self}/secrets/agy.yaml";

  geminiMd = pkgs.writeText "GEMINI.md" (
    builtins.replaceStrings [ "__AGY_IP__" ] [ myIp ] (builtins.readFile ./GEMINI.md)
  );

  forgejoSkill = pkgs.writeText "SKILL.md" (builtins.readFile ./forgejo-skill.md);

  mcpConfig = pkgs.writeText "mcp_config.json" (
    builtins.toJSON {
      mcpServers.forgejo = {
        command = lib.getExe config.nixosModules.forgejo-mcp.package;
      };
    }
  );
in
{
  imports = [
    lib.my.modules.gitWrapper
    lib.my.modules.fjWrapper
    lib.my.modules.forgejoMcpWrapper
  ];

  systemd.settings.Manager.DefaultTimeoutStopSec = lib.mkForce "5s";

  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "antigravity-cli" ];

  # ── SOPS ────────────────────────────────────────────────────────────────
  sops.age.keyFile = "/var/lib/sops-nix/key.age";

  sops.secrets."agy-ssh-key" = {
    sopsFile = agySecrets;
    owner = user;
  };

  sops.secrets."agy-fj-auth" = {
    sopsFile = agySecrets;
    owner = user;
  };

  services.git-wrapper = {
    secretName = "agy-ssh-key";
    signing = {
      name = "Antigravity";
      email = "git@amarek.pl";
    };
  };
  services.fj-wrapper.secretName = "agy-fj-auth";
  nixosModules.forgejo-mcp.secretName = "agy-fj-auth";

  # ── NixOS / Container Quirks ────────────────────────────────────────────
  # Nested Nix build sandboxing fails inside privateUsers systemd-nspawn.
  nix = {
    settings.sandbox = lib.mkForce false;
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
    "L+ ${stateDir}/.gemini/config/mcp_config.json - ${user} ${user} - ${mcpConfig}"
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
  system.stateVersion = lib.mkForce "25.11";
}
