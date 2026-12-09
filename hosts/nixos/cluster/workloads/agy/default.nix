# Antigravity CLI Remote Control workload (QEMU microVM with KVM isolation and writable /nix/store overlay).
{
  config,
  inputs,
  lib,
  pkgs,
  workload,
  ...
}:
let
  user = "agy";
  stateDir = "/var/lib/${user}";
  sshKeys = import ../../common/ssh-keys.nix;
  agySecrets = "${inputs.self}/secrets/agy.yaml";

  geminiMd = pkgs.writeText "GEMINI.md" (
    builtins.replaceStrings [ "__AGY_IP__" ] [ workload.ip ] (builtins.readFile ./GEMINI.md)
  );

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
    ../../common/nix-builder.nix
    lib.my.modules.gitWrapper
    lib.my.modules.forgejoMcpWrapper
  ];

  users.groups.${user}.gid = 973;
  users.users.${user} = {
    uid = 973;
    group = user;
    isSystemUser = true;
    shell = pkgs.bash;
    home = stateDir;
    linger = true;
    openssh.authorizedKeys.keys = sshKeys;
  };

  sops.secrets = {
    "agy-ssh-key" = {
      sopsFile = agySecrets;
      owner = user;
    };
    "agy-fj-auth" = {
      sopsFile = agySecrets;
      owner = user;
    };
  };

  services.git-wrapper = {
    secretName = "agy-ssh-key";
    signing = {
      name = "Antigravity";
      email = "agy@amarek.pl";
    };
  };
  nixosModules.forgejo-mcp.secretName = "agy-fj-auth";

  # Full KVM kernel isolation enables native Nix build sandboxing.
  nix.settings = {
    sandbox = true;
    trusted-users = [ user ];
  };

  programs.nix-ld.enable = true;

  systemd.tmpfiles.rules = [
    "d ${stateDir} 0750 ${user} ${user} - -"
    "d ${stateDir}/workspace 0750 ${user} ${user} - -"
    "d ${stateDir}/.gemini 0700 ${user} ${user} - -"
    "d ${stateDir}/.gemini/antigravity-cli 0700 ${user} ${user} - -"
    "d ${stateDir}/.gemini/config 0750 ${user} ${user} - -"
    "d ${stateDir}/.gemini/config/skills 0750 ${user} ${user} - -"

    "L+ ${stateDir}/.gemini/config/GEMINI.md - ${user} ${user} - ${geminiMd}"
    "L+ ${stateDir}/.gemini/config/mcp_config.json - ${user} ${user} - ${mcpConfig}"
  ];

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
}
