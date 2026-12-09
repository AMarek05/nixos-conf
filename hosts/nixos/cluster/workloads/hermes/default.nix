# Hermes Agent LXC workload (migrated from systemd-nspawn; planned for eventual retirement).
{
  config,
  inputs,
  lib,
  pkgs,
  workload,
  ...
}:
let
  cfg = config.services.hermes-agent;
  sshKeys = import ../../common/ssh-keys.nix;
  legacyHermesDir = ../../../server/containers/hermes;

  hermesSecrets = "${inputs.self}/secrets/hermes.yaml";
  sharedSecrets = "${inputs.self}/secrets/nix-shared.yaml";

  hermesSoulFile = pkgs.writeText "SOUL.md" (
    builtins.replaceStrings [ "__HERMES_IP__" ] [ workload.ip ] (
      builtins.readFile (legacyHermesDir + "/SOUL.md")
    )
  );
  hermesUserFile = pkgs.writeText "USER.md" (
    builtins.replaceStrings [ "__HERMES_IP__" ] [ workload.ip ] (
      builtins.readFile (legacyHermesDir + "/USER.md")
    )
  );

  hermesApiBaseUrl = "http://${workload.ip}:8642/v1";
in
{
  imports = [
    ../../common/nix-builder.nix
    inputs.hermes-agent.nixosModules.default
    lib.my.modules.gitWrapper
    lib.my.modules.forgejoMcpWrapper
    (legacyHermesDir + "/dashboard.nix")
    (legacyHermesDir + "/server.nix")
  ];

  networking.firewall = {
    allowedTCPPorts = [
      8080
      8642
      9119
      9120
    ];
    allowedUDPPorts = [ 41641 ];
  };

  # Hermes runs inside unprivileged LXC (shared RO /nix/store); disable nested Nix sandbox.
  nix.settings.sandbox = lib.mkForce false;

  users = {
    groups = {
      hermes.gid = 970;
      open-webui.gid = 969;
    };

    users = {
      hermes = {
        uid = 970;
        group = "hermes";
        isSystemUser = true;
        shell = pkgs.bash;
        home = "/var/lib/hermes";
        extraGroups = [ "systemd-journal" ];
        openssh.authorizedKeys.keys = sshKeys;
      };

      open-webui = {
        uid = 969;
        group = "open-webui";
        isSystemUser = true;
        description = "Open WebUI";
      };
    };
  };

  sops = {
    secrets = {
      "minimax-api-key" = {
        sopsFile = hermesSecrets;
        owner = "hermes";
      };
      "hermes-bot-key" = {
        sopsFile = hermesSecrets;
        owner = "hermes";
      };
      "hermes-api-key" = {
        sopsFile = hermesSecrets;
        owner = "hermes";
      };
      "claw-ssh-key" = {
        sopsFile = hermesSecrets;
        owner = "hermes";
      };
      "open-webui-api-key" = {
        sopsFile = hermesSecrets;
        owner = "root";
        mode = "0444";
      };
      "gh-token-hermes" = {
        sopsFile = sharedSecrets;
        key = "gh-token";
        owner = "hermes";
      };
      "fj-auth" = {
        sopsFile = hermesSecrets;
        owner = "hermes";
      };
      "dashboard-admin-password" = {
        sopsFile = hermesSecrets;
        owner = "hermes";
      };
    };

    templates = {
      "open-webui-env" = {
        owner = "open-webui";
        group = "open-webui";
        content = ''
          OPENAI_API_BASE_URLS=https://api.minimax.io/v1;${hermesApiBaseUrl}
          OPENAI_API_KEYS=${config.sops.placeholder."minimax-api-key"};${
            config.sops.placeholder."hermes-api-key"
          }
        '';
      };

      "hermes-env" = {
        owner = "hermes";
        group = "hermes";
        content = ''
          API_SERVER_HOST=0.0.0.0
          API_SERVER_KEY=${config.sops.placeholder."hermes-api-key"}

          MINIMAX_API_KEY=${config.sops.placeholder."minimax-api-key"}
          DISCORD_BOT_TOKEN=${config.sops.placeholder."hermes-bot-key"}
          GH_TOKEN=${config.sops.placeholder."gh-token-hermes"}
        '';
      };

      "hermes-dashboard-env" = {
        owner = "hermes";
        group = "hermes";
        content = ''
          HERMES_DASHBOARD_BASIC_AUTH_USERNAME=adam
          HERMES_DASHBOARD_BASIC_AUTH_PASSWORD=${config.sops.placeholder."dashboard-admin-password"}
        '';
      };
    };
  };

  services = {
    git-wrapper.signing = {
      name = "Hermes Agent";
      email = "hermes@amarek.pl";
    };

    hermes-agent = {
      enable = true;
      package = pkgs.hermes-agent;
      container.enable = false;

      user = "hermes";
      group = "hermes";
      createUser = false;
      stateDir = "/var/lib/hermes";

      environment = {
        DISCORD_HOME_CHANNEL = "1511502650338971758";
        AGENT_BROWSER_EXECUTABLE_PATH = "${pkgs.chromium}/bin/chromium";
      };

      mcpServers = {
        minimax-coding-plan = {
          command = "${pkgs.minimax-coding-plan-mcp}/bin/minimax-coding-plan-mcp";
          args = [ ];
          env.MINIMAX_API_KEY = "\${MINIMAX_API_KEY}";
          env.MINIMAX_API_HOST = "https://api.minimax.io";
        };

        fff =
          let
            fffState = "${cfg.stateDir}/.hermes/fff";
            fffBin = inputs.fff.packages.${pkgs.stdenv.hostPlatform.system}.fff-mcp;
          in
          {
            command = "${fffBin}/bin/fff-mcp";
            args = [
              "/var/lib/hermes/workspace"
              "--frecency-db"
              "${fffState}/frecency.db"
              "--history-db"
              "${fffState}/history.db"
              "--log-file"
              "${fffState}/fff-mcp.log"
              "--no-update-check"
            ];
          };

        forgejo = {
          command = lib.getExe config.nixosModules.forgejo-mcp.package;
          args = [ ];
        };
      };

      environmentFiles = [ config.sops.templates."hermes-env".path ];
      settings = import (legacyHermesDir + "/settings.nix");
    };

    tailscale = {
      enable = true;
      useRoutingFeatures = "none";
      openFirewall = false;
    };

    open-webui = {
      enable = false;
      stateDir = "/var/lib/open-webui";
      host = "0.0.0.0";
      port = 8080;
      openFirewall = false;
      environmentFile = config.sops.templates."open-webui-env".path;
    };
  };

  systemd = {
    settings.Manager.DefaultTimeoutStopSec = lib.mkForce "2s";

    tmpfiles.rules = [
      "d ${cfg.stateDir}/.hermes/memories 2770 ${cfg.user} ${cfg.group} - -"
      "d ${cfg.stateDir}/.hermes/fff 2770 ${cfg.user} ${cfg.group} - -"
      "L+ ${cfg.stateDir}/.hermes/SOUL.md - ${cfg.user} ${cfg.group} - ${hermesSoulFile}"
      "L+ ${cfg.stateDir}/.hermes/memories/USER.md - ${cfg.user} ${cfg.group} - ${hermesUserFile}"
    ];

    services.hermes-agent.serviceConfig = {
      TimeoutStopSec = "5s";
      KillSignal = lib.mkForce "SIGTERM";
      KillMode = "process";
      SendSIGKILL = false;
    };
  };

  environment.systemPackages = with pkgs; [
    hermes-agent
    gawk
    fd
    python3
    nodejs
    dig
    agent-browser
  ];

  system.stateVersion = lib.mkForce "24.11";
}
