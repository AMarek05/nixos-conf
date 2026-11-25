# modules/custom/forgejoMcpWrapper.nix
#
# Wrapper around `forgejo-mcp` that reads the Forgejo API token from the
# SOPS-managed secret `sops.secrets.<secretName>` into `FORGEJO_ACCESS_TOKEN`
# at invocation time (keeping the token out of `/nix/store` and `/proc/*/cmdline`).
#
# The SOPS secret MUST be declared in this evaluation.
#
# Consumers:
#   imports = [ lib.my.modules.forgejoMcpWrapper ];
#
# Reference `${lib.getExe config.nixosModules.forgejo-mcp.package}` in
# MCP client configs (`mcp_config.json`, `services.hermes-agent.mcpServers`).
{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.nixosModules.forgejo-mcp;

  secretName = cfg.secretName;
  secretPath = config.sops.secrets.${secretName}.path or null;

  package = pkgs.writeShellScriptBin "forgejo-mcp" ''
    set -euo pipefail

    TOKEN_PATH="${toString secretPath}"
    if [[ -f "$TOKEN_PATH" ]]; then
      export FORGEJO_ACCESS_TOKEN="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "$TOKEN_PATH")"
    fi

    export FORGEJO_URL="${cfg.url}"
    exec ${lib.getExe pkgs.forgejo-mcp} -transport "${cfg.transport}" ${lib.escapeShellArgs cfg.extraArgs} "$@"
  '';
in
{
  options.nixosModules.forgejo-mcp = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Install the `forgejo-mcp` wrapper that injects `FORGEJO_ACCESS_TOKEN`
        from `sops.secrets.<secretName>` at runtime.
      '';
    };

    secretName = lib.mkOption {
      type = lib.types.str;
      default = "fj-auth";
      description = "Name of the sops.secrets entry holding the Forgejo API token.";
    };

    url = lib.mkOption {
      type = lib.types.str;
      default = "https://git.amarek.pl";
      description = "Forgejo instance URL passed via FORGEJO_URL.";
    };

    transport = lib.mkOption {
      type = lib.types.enum [
        "stdio"
        "sse"
        "http"
      ];
      default = "stdio";
      description = "MCP transport passed to forgejo-mcp -transport.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional flags passed to forgejo-mcp.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      visible = false;
      default = package;
      description = ''
        The wrapper derivation. Reference via
        `lib.getExe config.nixosModules.forgejo-mcp.package` in MCP configs.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.sops.secrets ? ${secretName};
        message = ''
          nixosModules.forgejo-mcp is enabled, but sops.secrets."${secretName}"
          is not declared in this evaluation. Either declare the SOPS
          secret (e.g. in the host or container config) or set
          nixosModules.forgejo-mcp.enable = false.
        '';
      }
    ];

    environment.systemPackages = [ cfg.package ];
  };
}
