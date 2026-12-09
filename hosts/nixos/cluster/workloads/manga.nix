# Manga workload: Kavita reader + Kaizoku (Podman OCI) + dedicated PostgreSQL + Redis.
{
  config,
  inputs,
  lib,
  ...
}:
{
  networking.firewall = {
    allowedTCPPorts = [
      5000
      3010
    ];
    interfaces."podman+".allowedTCPPorts = [ 6379 ];
  };

  sops = {
    age.keyFile = "/var/lib/sops-nix/key.age";
    secrets."kavita-token" = {
      sopsFile = inputs.self + "/secrets/manga.yaml";
      owner = "kavita";
      group = "manga";
      mode = "0440";
    };
  };

  users = {
    groups.manga.gid = 972;
    users = {
      kapowarr = {
        isSystemUser = true;
        group = "manga";
        uid = 972;
      };
      adam.extraGroups = [ "manga" ];
      kavita.extraGroups = [ "manga" ];
    };
  };

  systemd.tmpfiles.rules = [
    "d /media/manga 0775 kapowarr manga - -"
    "d /media/manga/downloads 0775 kapowarr manga - -"
    "d /media/manga/library 0775 kapowarr manga - -"
    "d /var/lib/kaizoku/config 0775 972 manga - -"
  ];

  virtualisation = {
    podman.enable = true;

    oci-containers = {
      backend = "podman";
      containers.kaizoku = {
        image = "ghcr.io/oae/kaizoku:latest";
        extraOptions = [ "--add-host=host.containers.internal:host-gateway" ];
        ports = [ "3010:3000" ];
        environment = {
          DATABASE_URL = "postgresql://kaizoku@localhost/kaizoku?host=/run/postgresql";
          REDIS_HOST = "host.containers.internal";
          REDIS_PORT = "6379";
          PUID = "972";
          PGID = "972";
          TZ = "Europe/Warsaw";
        };
        volumes = [
          "/var/lib/kaizoku/config:/config"
          "/media/manga/library:/data"
          "/run/postgresql:/run/postgresql:rw"
        ];
      };
    };
  };

  services = {
    kavita = {
      enable = true;
      credentials.token_key = config.sops.secrets."kavita-token".path;
      settings = {
        Port = 5000;
        IpAddresses = "0.0.0.0";
      };
    };

    postgresql = {
      enable = true;
      ensureDatabases = [ "kaizoku" ];
      ensureUsers = [
        {
          name = "kaizoku";
          ensureDBOwnership = true;
        }
      ];
      authentication = lib.mkBefore ''
        local   kaizoku   kaizoku           trust
      '';
    };

    redis.servers.kaizoku = {
      enable = true;
      port = 6379;
      bind = "0.0.0.0";
      settings."protected-mode" = "no";
    };
  };
}
