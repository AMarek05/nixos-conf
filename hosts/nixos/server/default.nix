{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
let
  hermes-address = config.containers.hermes.localAddress;

  vwcfg = config.services.vaultwarden.config;

  qbitPort = config.services.qbittorrent.webuiPort;
  forgejoPort = config.services.forgejo.settings.server.HTTP_PORT;
  atticPort = config.services.atticd.port;
in
{
  imports = [
    ./graphics.nix
    ./attic.nix
    ./vaultwarden.nix
    ./reader.nix
    ./caddy.nix

    lib.my.modules.image-proxy
    lib.my.modules.containers
  ];

  nixosModules.containers = {
    enable = true;
    basePath = ./containers;

    sharedModules = [
      ./containers/common.nix

      inputs.sops-nix.nixosModules.sops
    ];

    instances = {
      "hermes" = {
        slot = 0;
        configFile = "hermes/default.nix";
        internalUid = 970;

        ports = [
          8080
          8642
          9119
          9120
        ];

        udpPorts = [
          41641
        ];

        bindMounts = {
          "/var/lib/sops-nix/key.age" = {
            hostPath = "/var/lib/sops-nix/hermes_key.age";
            isReadOnly = true;
          };
        };
      };

      "runner" = {
        slot = 1;
        internalUid = 971;
        bindMounts = {
          "/var/lib/sops-nix/key.age" = {
            hostPath = "/var/lib/sops-nix/runner_key.age";
            isReadOnly = true;
          };
        };
      };

      "agy" = {
        slot = 2;
        configFile = "agy/default.nix";
        internalUid = 973;

        trustedInterface = false;
        allowedHostTCPPorts = [
          443
          2222
        ];

        bindMounts = {
          "/var/lib/sops-nix/key.age" = {
            hostPath = "/var/lib/sops-nix/agy_key.age";
            isReadOnly = true;
          };
        };
      };
    };
  };

  sops.age.sshKeyPaths = [ "/var/lib/sops-nix/age_key" ];

  sops.secrets."cloudflare_dns_key" = {
    sopsFile = ../../../secrets/serv.yaml;
    owner = "acme";
    group = "acme";
    mode = "0400";
  };

  sops.secrets."newt_env" = {
    sopsFile = ../../../secrets/serv.yaml;

    owner = "adam";
    group = "adam";
    mode = "0444";
  };

  fileSystems."/media" = {
    device = "/dev/disk/by-uuid/6ec56f8e-689b-42fc-8a70-108d77fdeba3";
    fsType = "ext4";
  };

  fileSystems."/nix" = {
    device = "/dev/disk/by-uuid/7993d92d-68b8-4b31-8397-c3ed230c1715";
    fsType = "ext4";
  };

  security.acme = {
    acceptTerms = true;
    defaults = {
      email = "amarek05@pm.me";
    };

    certs."amarek.pl" = {
      domain = "*.amarek.pl";
      extraDomainNames = [ "amarek.pl" ];
      dnsProvider = "cloudflare";

      environmentFile = pkgs.writeText "acme-cf-env" ''
        CLOUDFLARE_PROPAGATION_TIMEOUT=300
        CLOUDFLARE_POLLING_INTERVAL=5
        LEGO_DISABLE_CNAME_SUPPORT=true
      '';

      extraLegoFlags = [
        "--dns.propagation.wait"
        "30s"
      ];

      credentialFiles = {
        "CLOUDFLARE_DNS_API_TOKEN_FILE" = config.sops.secrets."cloudflare_dns_key".path;
      };
    };
  };

  networking.firewall.allowedTCPPorts = [
    22
    80
    443
    2222
    18789
    8642
  ];

  networking.firewall.allowedUDPPorts = [
    51820
    21820
  ];

  nixpkgs.overlays = [
    (final: prev: {
      sillytavern = prev.sillytavern.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          mkdir -p $out/lib/node_modules/sillytavern/public/scripts/extensions/third-party
          # Fix: add cache headers to express.static so browsers dont re-download
          # hundreds of MB of JS/CSS/avatars on every reload. The express.static
          # call had {} (max-age=0) while only the HTML entry point was cache-busted.
          sed -i "s|app.use(express.static(path.join(serverDirectory, 'public'), {}));|app.use(express.static(path.join(serverDirectory, 'public'), { maxAge: '7d', etag: true }));|" \
            $out/lib/node_modules/sillytavern/src/server-main.js
        '';
      });
    })
  ];

  services.sillytavern = {
    enable = true;
    configFile = "/var/lib/SillyTavern/config.yaml.bak";

    port = 8000;
  };

  services.image-proxy = {
    enable = true;
    port = 8765;
    upstream.envFile = config.sops.templates."image-proxy-env".path;
  };

  services.newt = {
    enable = true;

    environmentFile = config.sops.secrets."newt_env".path;
  };

  services.jellyfin = {
    enable = true;

    openFirewall = true;

    hardwareAcceleration = {
      enable = true;
      type = "qsv";
      device = "/dev/dri/renderD128";
    };

    forceEncodingConfig = true;

    transcoding = {
      enableToneMapping = true;
      enableHardwareEncoding = true;

      hardwareDecodingCodecs = {
        h264 = true;
        hevc = true;
        hevc10bit = true;
        vp9 = true;
        av1 = true;
      };

      hardwareEncodingCodecs = {
        hevc = true;
        av1 = false;
      };
    };
  };

  services.qbittorrent = {
    enable = true;

    webuiPort = 8181;
    openFirewall = true;
  };

  users.users.jellyfin.extraGroups = [
    "render"
    "video"
  ];

  users.users.sonarr.extraGroups = [ "jellyfin" ];
  users.users.radarr.extraGroups = [ "jellyfin" ];
  users.users.bazarr.extraGroups = [ "jellyfin" ];

  users.users.adam.extraGroups = [
    "jellyfin"
    "sillytavern"
  ];

  services.bazarr = {
    enable = true;

    openFirewall = true;
  };

  services.sonarr = {
    enable = true;

    openFirewall = true;
  };

  services.radarr = {
    enable = true;

    openFirewall = true;
  };

  services.forgejo = {
    enable = true;

    package = pkgs.forgejo;

    user = "git";
    group = "git";

    lfs.enable = true;

    database = {
      type = "postgres";
      createDatabase = true;

      user = "git";
      name = "git";

      socket = "/run/postgresql";
    };

    settings.service.DISABLE_REGISTRATION = true;

    settings.server = {
      DOMAIN = "git.amarek.pl";
      ROOT_URL = "https://git.amarek.pl/";

      START_SSH_SERVER = true;

      SSH_LISTEN_PORT = 2222;

      SSH_PORT = 22;
      SSH_DOMAIN = "amarek.pl";
    };

    settings.repository.ENABLE_PUSH_CREATE_USER = true;

    settings."repository.signing" = {
      FORMAT = "ssh";
      SIGNING_KEY = "/var/lib/forgejo/ssh-signing-key.pub";
      SIGNING_NAME = "Forgejo";
      SIGNING_EMAIL = "noreply@amarek.pl";

      INITIAL_COMMIT = "always";
      WIKI = "always";
      CRUD_ACTIONS = "always";
      MERGES = "always";
    };
  };

  systemd.services.forgejo-hard-gc = {
    description = "Hard Garbage Collection for Forgejo Repositories";
    serviceConfig = {
      Type = "oneshot";
      User = config.services.forgejo.user; # usually "forgejo" or "git"
      Group = config.services.forgejo.group;
      Nice = 19;
      CPUSchedulingPolicy = "idle";
      IOSchedulingClass = "idle";
    };

    path = [
      pkgs.git
      pkgs.findutils
      pkgs.coreutils
    ];

    script = ''
      set -euo pipefail

      REPOS_DIR="${config.services.forgejo.stateDir}"
      if [ ! -d "$REPOS_DIR" ]; then
        echo "Repository directory $REPOS_DIR not found!"
        exit 1
      fi

      echo "Starting deep Git GC across repositories in $REPOS_DIR..."

      find "$REPOS_DIR" -type d -name "*.git" | while read -r repo; do
        echo "=== Compacting $repo ==="
        pushd "$repo" > /dev/null

        # 1. Expire reflogs older than 14 days
        git reflog expire --all --expire=14.days.ago || true

        # 2. Rebuild the pack, discarding unreachable blobs older than 14 days
        git repack -a -d --cruft --cruft-expiration=14.days.ago || true

        # 3. Prune dangling loose objects older than 14 days
        git prune --expire=14.days.ago || true

        popd > /dev/null
      done

      echo "Hard GC complete."
    '';
  };

  # Run weekly at 03:30 AM
  systemd.timers.forgejo-hard-gc = {
    description = "Weekly Deep Git GC for Forgejo";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Sun *-*-* 03:30:00";
      Persistent = true;
      RandomizedDelaySec = "1800";
    };
  };

  users.users.git = {
    home = config.services.forgejo.stateDir;
    useDefaultShell = true;
    group = "git";
    isSystemUser = true;
  };

  users.groups.git = { };

  services.caddy.enable = true;

  nixosModules.vhosts = {
    "jellyfin".port = 8096;

    "qbit".port = qbitPort;

    "git".port = forgejoPort;

    "cache".port = atticPort;

    "vault" = {
      address = vwcfg.ROCKET_ADDRESS;
      port = vwcfg.ROCKET_PORT;
    };

    "hermes" = {
      address = hermes-address;
      port = 9119;
    };

    webui = {
      address = hermes-address;
      port = 8080;
    };

    "st" = {
      port = 8000;
      proxyConfig = ''
        transport http {
          keepalive 5s
          versions 2 1.1
        }
      '';
      extraConfig = ''
        @thumbnail path /thumbnail*
        header @thumbnail Cache-Control "public, max-age=3600"
      '';
    };

  };
}
