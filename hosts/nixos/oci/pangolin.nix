{
  config,
  pkgs,
  lib,
  ...
}:
{
  users.users.adam.extraGroups = [ "fossorial" ];

  services.pangolin = {
    enable = true;

    package = import ./pangolin-wrapper-fix.nix {
      pkg = pkgs.fosrl-pangolin.override {
        edition = "enterprise";
      };
    };

    openFirewall = true;
    baseDomain = "amarek.pl";
    dashboardDomain = "pangolin.amarek.pl";
    letsEncryptEmail = "amarek05@pm.me";
    dnsProvider = "cloudflare";

    dataDir = "/var/lib/pangolin";
    environmentFile = "/etc/nixos/secrets/pangolin.env";

    settings = {
      app = {
        dashboard_url = "https://pangolin.amarek.pl";
        log_level = "info";
        telemetry.anonymous_usage = true;
      };
      gerbil = {
        start_port = 51820;
        base_endpoint = "pangolin.amarek.pl";
      };
      domains.domain1 = {
        base_domain = "amarek.pl";
        prefer_wildcard_cert = true;
      };
      server = {
        cors = {
          origins = [ "https://pangolin.amarek.pl" ];
          methods = [
            "GET"
            "POST"
            "PUT"
            "DELETE"
            "PATCH"
          ];
          allowed_headers = [
            "X-CSRF-Token"
            "Content-Type"
          ];
          credentials = false;
        };
      };
      flags = {
        require_email_verification = false;
        disable_signup_without_invite = true;
        disable_user_create_org = false;
        allow_raw_resources = true;
      };
    };
  };

  systemd.services.pangolin = {
    serviceConfig = {
      CapabilityBoundingSet = [
        "CAP_DAC_READ_SEARCH"
        "CAP_NET_BIND_SERVICE"
      ];
      AmbientCapabilities = [ "CAP_DAC_READ_SEARCH" ];
    };
  };

  services.traefik.environmentFiles = [
    config.sops.templates."traefik-cloudflare-env".path
  ];

  services.traefik.staticConfigOptions = {
    accessLog = {
      filePath = "/var/log/traefik/access.log";
      format = "json";
    };
    entryPoints = {
      tcp-22.address = ":22/tcp";
      web.http.middlewares = [ "custom-errors@file" ];
      websecure.http.middlewares = [ "custom-errors@file" ];
    };
  };

  systemd.services.traefik.serviceConfig = {
    LogsDirectory = "traefik";
    LogsDirectoryMode = "0755";
  };

  services.logrotate.settings."/var/log/traefik/access.log" = {
    frequency = "daily";
    rotate = 14;
    compress = true;
    delaycompress = true;
    missingok = true;
    notifempty = true;
    postrotate = "${pkgs.systemd}/bin/systemctl kill -s USR1 traefik.service";
  };

  services.traefik.staticConfigOptions.providers.http.endpoint =
    lib.mkForce "http://127.0.0.1:3001/api/v1/traefik-config";

  services.traefik.dynamicConfigOptions.http = {
    services.int-api-service.loadBalancer.servers = [
      { url = "http://127.0.0.1:3000"; }
    ];

    services.error-pages-svc.loadBalancer = {
      passHostHeader = false;
      servers = [
        { url = "http://127.0.0.1:8081"; }
      ];
    };

    middlewares.custom-errors.errors = {
      status = [ "400-599" ];
      service = "error-pages-svc";
      query = "/{status}.html";
    };

    routers.error-pages-router = {
      rule = "PathRegexp(`^/[0-9]{3}\\.html$`)";
      service = "error-pages-svc";
      priority = 99999;
      entryPoints = [
        "web"
        "websecure"
      ];
    };

    routers.catch-all-fallback = {
      rule = "PathPrefix(`/`)";
      service = "error-pages-svc";
      priority = 1;
      entryPoints = [
        "web"
        "websecure"
      ];
      middlewares = [ "custom-errors@file" ];
    };
  };

  networking.firewall.allowedTCPPorts = [ 22 ];
  networking.firewall.allowedUDPPorts = [
    51820
    21820
  ];

  sops.templates."traefik-cloudflare-env" = {
    owner = "traefik";
    group = "fossorial";
    mode = "0440";
    content = ''
      CF_DNS_API_TOKEN=${config.sops.placeholder."cloudflare_dns_key"}
    '';
  };

  sops.secrets."cloudflare_dns_key" = {
    sopsFile = ../../../secrets/serv.yaml;
  };

  sops.secrets."cscli_enroll_key" = {
    sopsFile = ../../../secrets/serv.yaml;
  };

  sops.age.sshKeyPaths = [ "/var/lib/sops-nix/age_key" ];

  services.crowdsec = {
    enable = true;
    readOnlyPaths = [ "/var/log/traefik" ];
    hub.collections = [
      "crowdsecurity/linux"
      "crowdsecurity/traefik"
    ];
    settings = {
      config.api.server = {
        enable = true;
        online_client.credentials_path = "/var/lib/crowdsec/data/online_api_credentials.yaml";
      };
      console.enrollKeyFile = config.sops.secrets."cscli_enroll_key".path;
      acquisitions = [
        {
          source = "file";
          filename = "/var/log/traefik/access.log";
          labels.type = "traefik";
        }
        {
          source = "journalctl";
          journalctl_filter = [ "_SYSTEMD_UNIT=sshd.service" ];
          labels.type = "syslog";
        }
      ];
      parsers.s02Enrich = [
        {
          name = "amarek/whitelist-nix-cache";
          description = "Whitelist Nix binary cache (cache.amarek.pl) to prevent narinfo 404 bursts from triggering http-probing bans";
          whitelist = {
            reason = "Nix binary cache is key-protected and normal substitution produces bursts of 404 narinfo misses";
            expression = [
              "evt.Meta.log_type == 'http_access-log' && evt.Meta.target_fqdn == 'cache.amarek.pl' && !(evt.Meta.http_status in ['401', '403'])"
            ];
          };
        }
        {
          name = "amarek/whitelist-git-lfs";
          description = "Whitelist Forgejo Git LFS endpoints (git.amarek.pl) to prevent parallel object downloads from triggering http-crawl-non_statics bans";
          whitelist = {
            reason = "Git LFS fetches many distinct extensionless object URLs in parallel, which trips http-crawl-non_statics";
            expression = [
              "evt.Meta.log_type == 'http_access-log' && evt.Meta.target_fqdn == 'git.amarek.pl' && evt.Meta.http_path contains '/info/lfs/' && !(evt.Meta.http_status in ['401', '403'])"
            ];
          };
        }
      ];
    };
  };

  services.crowdsec-firewall-bouncer.enable = true;

  systemd.tmpfiles.rules = [
    "d /var/lib/crowdsec 0755 crowdsec crowdsec - -"
    "d /var/log/traefik 0755 traefik fossorial - -"
    "d /etc/nixos/secrets 0755 root root - -"
    "d /var/lib/pangolin/config/letsencrypt 0750 traefik fossorial - -"
    "z /var/lib/pangolin/config/letsencrypt/acme.json 0600 traefik fossorial - -"
  ];

  systemd.services.pangolin-env-init = {
    wantedBy = [ "multi-user.target" ];
    before = [ "pangolin.service" ];
    requiredBy = [ "pangolin.service" ];
    after = [ "systemd-tmpfiles-setup.service" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };

    script = ''
      set -e
      f="/etc/nixos/secrets/pangolin.env"

      if [ -f "$f" ]; then 
        exit 0
      fi

      install -d -m 0755 /etc/nixos/secrets
      umask 037
      s=$(head -c 32 /dev/urandom | base64 -w 0)
      printf 'SERVER_SECRET=%s\n' "$s" > "$f"

      chown pangolin:fossorial "$f"
      chmod 0640 "$f"
    '';
  };

  virtualisation.oci-containers.containers.error-pages = {
    image = "ghcr.io/tarampampam/error-pages:3";
    environment.TEMPLATE_NAME = "connection";
    ports = [ "127.0.0.1:8081:8080" ];
  };
}
