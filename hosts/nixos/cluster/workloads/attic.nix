# Pure Attic binary cache server with dedicated local PostgreSQL.
# Weekly flake updates and cache population run on `runner` via Forgejo Actions.
{
  config,
  inputs,
  ...
}:
let
  atticSecrets = inputs.self + "/secrets/attic.yaml";
  atticPort = 8888;
in
{
  imports = [
    inputs.attic.nixosModules.atticd
  ];

  networking.firewall.allowedTCPPorts = [ atticPort ];

  sops = {
    age.keyFile = "/var/lib/sops-nix/key.age";

    secrets."attic_token" = {
      sopsFile = atticSecrets;
      owner = "atticd";
      group = "atticd";
    };

    templates."attic_rsa_token" = {
      owner = "atticd";
      content = ''
        ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=${config.sops.placeholder."attic_token"}
      '';
    };
  };

  users.users.atticd = {
    isSystemUser = true;
    group = "atticd";
  };
  users.groups.atticd = { };

  services.postgresql = {
    enable = true;
    ensureDatabases = [ "atticd" ];
    ensureUsers = [
      {
        name = "atticd";
        ensureDBOwnership = true;
      }
    ];
  };

  services.atticd = {
    enable = true;
    environmentFile = config.sops.templates."attic_rsa_token".path;
    user = "atticd";
    group = "atticd";

    settings = {
      listen = "[::]:${toString atticPort}";
      database.url = "postgresql://atticd@%2Frun%2Fpostgresql/atticd";
      garbage-collection.default-retention-period = "14 days";

      chunking = {
        nar-size-threshold = 64 * 1024;
        min-size = 256 * 1024;
        avg-size = 1 * 1024 * 1024;
        max-size = 4 * 1024 * 1024;
      };
    };
  };

  systemd.services.atticd = {
    requires = [ "postgresql.service" ];
    after = [ "postgresql.service" ];
  };
}
