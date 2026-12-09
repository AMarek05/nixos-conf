# Unified nix-hypervisor cluster topology for Adam's homelab (node-01).
{
  nodes.node-01 = {
    system = "x86_64-linux";
    lanIp = "192.168.18.20";
    # Match Proxmox staging VM (`ens18`); update to bare-metal NIC (e.g. `enp3s0`/`eno1`) on cutover.
    uplinkInterface = "ens18";
    sshUser = "root";
    storage = {
      driver = "btrfs";
      basePath = "/var/lib/nix-hypervisor";
    };
    hostModules = [
      ./nodes/node-01.nix
    ];
  };

  networks = {
    domain = "amarek.pl";
    internalDomain = "internal.amarek.pl";
    shortDomain = "home";
    lanCidrs = [ "192.168.18.0/24" ];

    zones = {
      infra = {
        cidr = "10.20.20.0/24";
        gateway = "10.20.20.1";
        allowWan = true;
        # Allow admin LXC (`10.20.20.2`) to ProxyJump SSH to bare-metal host `10.20.20.1:22`.
        allowedHostTCPPorts = [ 22 ];
      };
      svc = {
        cidr = "10.20.30.0/24";
        gateway = "10.20.30.1";
        allowWan = true;
      };
      sandbox = {
        cidr = "10.20.40.0/24";
        gateway = "10.20.40.1";
        allowWan = true;
        blockLan = true;
      };
    };

    policies = [
      # Ingress (Caddy + Newt) -> br-svc backends
      {
        from = "infra";
        to = "svc";
        sourceIps = [ "10.20.20.10" ];
        destIps = [ "10.20.30.10" ];
        proto = "tcp";
        ports = [ 8096 ];
        comment = "ingress to media (Jellyfin)";
      }
      {
        from = "infra";
        to = "svc";
        sourceIps = [ "10.20.20.10" ];
        destIps = [ "10.20.30.11" ];
        proto = "tcp";
        ports = [ 8181 ];
        comment = "ingress to arr (qBittorrent)";
      }
      {
        from = "infra";
        to = "svc";
        sourceIps = [ "10.20.20.10" ];
        destIps = [ "10.20.30.12" ];
        proto = "tcp";
        ports = [
          5000
          3010
        ];
        comment = "ingress to manga (Kavita + Kaizoku)";
      }
      {
        from = "infra";
        to = "svc";
        sourceIps = [ "10.20.20.10" ];
        destIps = [ "10.20.30.13" ];
        proto = "tcp";
        ports = [ 8000 ];
        comment = "ingress to rp (SillyTavern)";
      }

      # Ingress -> br-sandbox (Hermes dashboard & WebUI)
      {
        from = "infra";
        to = "sandbox";
        sourceIps = [ "10.20.20.10" ];
        destIps = [ "10.20.40.11" ];
        proto = "tcp";
        ports = [
          8080
          9119
        ];
        comment = "ingress to hermes";
      }

      # Admin Tailscale subnet router (SNAT) + SSH jump host -> svc and sandbox
      {
        from = "infra";
        to = "svc";
        sourceIps = [ "10.20.20.2" ];
        proto = "any";
        comment = "admin Tailscale/SSH access to svc";
      }
      {
        from = "infra";
        to = "sandbox";
        sourceIps = [ "10.20.20.2" ];
        proto = "any";
        comment = "admin Tailscale/SSH access to sandbox";
      }

      # br-svc -> DNS only
      {
        from = "svc";
        to = "infra";
        destIps = [ "10.20.20.5" ];
        proto = "any";
        ports = [ 53 ];
        comment = "svc DNS queries";
      }

      # br-sandbox -> DNS, Caddy HTTPS (git/cache), Forgejo SSH, and runner -> Attic
      {
        from = "sandbox";
        to = "infra";
        destIps = [ "10.20.20.5" ];
        proto = "any";
        ports = [ 53 ];
        comment = "sandbox DNS queries";
      }
      {
        from = "sandbox";
        to = "infra";
        destIps = [ "10.20.20.10" ];
        proto = "tcp";
        ports = [ 443 ];
        comment = "sandbox HTTPS via ingress (git/cache)";
      }
      {
        from = "sandbox";
        to = "infra";
        destIps = [ "10.20.20.11" ];
        proto = "tcp";
        ports = [ 2222 ];
        comment = "sandbox Git SSH to forgejo";
      }
      {
        from = "sandbox";
        to = "infra";
        sourceIps = [ "10.20.40.12" ];
        destIps = [ "10.20.20.13" ];
        proto = "tcp";
        ports = [ 8888 ];
        comment = "runner direct Attic push";
      }
    ];
  };

  workloads = {
    # ── br-infra (10.20.20.0/24) ────────────────────────────────────────────
    dns = {
      engine = "lxc";
      node = "node-01";
      zone = "infra";
      ip = "10.20.20.5";
      slot = 0;
      roles = [ "dns" ];
      cores = 1;
      memoryMB = 256;
      modules = [ ./workloads/dns.nix ];
    };

    admin = {
      engine = "lxc";
      node = "node-01";
      zone = "infra";
      ip = "10.20.20.2";
      slot = 1;
      roles = [ "bastion" ];
      cores = 1;
      memoryMB = 256;
      devices = [ "tun" ];
      modules = [ ./workloads/admin.nix ];
    };

    ingress = {
      engine = "lxc";
      node = "node-01";
      zone = "infra";
      ip = "10.20.20.10";
      slot = 2;
      roles = [ "ingress" ];
      cores = 1;
      memoryMB = 256;
      sopsKeyFile = "/var/lib/sops-nix/guests/ingress.age";
      mounts.acme = {
        guestPath = "/var/lib/acme";
        mode = "shifted";
      };
      modules = [ ./workloads/ingress.nix ];
    };

    forgejo = {
      engine = "lxc";
      node = "node-01";
      zone = "infra";
      ip = "10.20.20.11";
      slot = 10;
      cores = 2;
      memoryMB = 1024;
      ingress = {
        subdomain = "git";
        port = 3000;
      };
      mounts = {
        state = {
          guestPath = "/var/lib/forgejo";
          mode = "shifted";
        };
        postgres = {
          guestPath = "/var/lib/postgresql";
          mode = "shifted";
        };
      };
      modules = [ ./workloads/forgejo.nix ];
    };

    vaultwarden = {
      engine = "lxc";
      node = "node-01";
      zone = "infra";
      ip = "10.20.20.12";
      slot = 11;
      cores = 1;
      memoryMB = 256;
      ingress = {
        subdomain = "vault";
        port = 8222;
      };
      mounts = {
        state = {
          guestPath = "/var/lib/vaultwarden";
          mode = "shifted";
        };
        postgres = {
          guestPath = "/var/lib/postgresql";
          mode = "shifted";
        };
      };
      modules = [ ./workloads/vaultwarden.nix ];
    };

    attic = {
      engine = "lxc";
      node = "node-01";
      zone = "infra";
      ip = "10.20.20.13";
      slot = 12;
      cores = 1;
      memoryMB = 512;
      sopsKeyFile = "/var/lib/sops-nix/guests/attic.age";
      ingress = {
        subdomain = "cache";
        port = 8888;
      };
      mounts = {
        state = {
          guestPath = "/var/lib/atticd";
          mode = "shifted";
        };
        postgres = {
          guestPath = "/var/lib/postgresql";
          mode = "shifted";
        };
      };
      modules = [ ./workloads/attic.nix ];
    };

    # ── br-svc (10.20.30.0/24) ──────────────────────────────────────────────
    media = {
      engine = "lxc";
      node = "node-01";
      zone = "svc";
      ip = "10.20.30.10";
      slot = 20;
      cores = 4;
      memoryMB = 2048;
      devices = [ "intel-qsv" ];
      ingress = {
        subdomain = "jellyfin";
        port = 8096;
      };
      mounts = {
        media = {
          hostPath = "/var/lib/nix-hypervisor/shared/media";
          guestPath = "/media";
          mode = "idmap";
        };
        state = {
          guestPath = "/var/lib/jellyfin";
          mode = "shifted";
        };
      };
      modules = [ ./workloads/media.nix ];
    };

    arr = {
      engine = "lxc";
      node = "node-01";
      zone = "svc";
      ip = "10.20.30.11";
      slot = 21;
      cores = 2;
      memoryMB = 1536;
      ingress = {
        subdomain = "qbit";
        port = 8181;
      };
      mounts = {
        media = {
          hostPath = "/var/lib/nix-hypervisor/shared/media";
          guestPath = "/media";
          mode = "idmap";
        };
        qbittorrent = {
          guestPath = "/var/lib/qBittorrent";
          mode = "shifted";
        };
        sonarr = {
          guestPath = "/var/lib/sonarr";
          mode = "shifted";
        };
        radarr = {
          guestPath = "/var/lib/radarr";
          mode = "shifted";
        };
        bazarr = {
          guestPath = "/var/lib/bazarr";
          mode = "shifted";
        };
      };
      modules = [ ./workloads/arr.nix ];
    };

    manga = {
      engine = "lxc";
      node = "node-01";
      zone = "svc";
      ip = "10.20.30.12";
      slot = 22;
      cores = 2;
      memoryMB = 1024;
      nesting = true;
      sopsKeyFile = "/var/lib/sops-nix/guests/manga.age";
      ingress = [
        {
          subdomain = "reader";
          port = 5000;
        }
        {
          subdomain = "manga";
          port = 3010;
        }
      ];
      mounts = {
        manga = {
          hostPath = "/var/lib/nix-hypervisor/shared/media/manga";
          guestPath = "/media/manga";
          mode = "idmap";
        };
        kavita = {
          guestPath = "/var/lib/kavita";
          mode = "shifted";
        };
        kaizoku = {
          guestPath = "/var/lib/kaizoku";
          mode = "shifted";
        };
        postgres = {
          guestPath = "/var/lib/postgresql";
          mode = "shifted";
        };
      };
      modules = [ ./workloads/manga.nix ];
    };

    rp = {
      engine = "lxc";
      node = "node-01";
      zone = "svc";
      ip = "10.20.30.13";
      slot = 23;
      cores = 1;
      memoryMB = 512;
      sopsKeyFile = "/var/lib/sops-nix/guests/rp.age";
      ingress = {
        subdomain = "st";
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
      mounts.state = {
        guestPath = "/var/lib/SillyTavern";
        mode = "shifted";
      };
      modules = [ ./workloads/rp.nix ];
    };

    # ── br-sandbox (10.20.40.0/24) ──────────────────────────────────────────
    hermes = {
      engine = "lxc";
      node = "node-01";
      zone = "sandbox";
      ip = "10.20.40.11";
      slot = 30;
      cores = 2;
      memoryMB = 1024;
      devices = [ "tun" ];
      sopsKeyFile = "/var/lib/sops-nix/guests/hermes.age";
      ssh.user = "hermes";
      ingress = [
        {
          subdomain = "hermes";
          port = 9119;
        }
        {
          subdomain = "webui";
          port = 8080;
        }
      ];
      mounts.state = {
        guestPath = "/var/lib/hermes";
        mode = "shifted";
        guestUid = 970;
        guestGid = 970;
        dirMode = "0750";
      };
      modules = [ ./workloads/hermes ];
    };

    runner = {
      engine = "qemu";
      node = "node-01";
      zone = "sandbox";
      ip = "10.20.40.12";
      slot = 31;
      cores = 6;
      memoryMB = 6144;
      sopsKeyFile = "/var/lib/sops-nix/guests/runner.age";
      ssh.user = "runner";
      qemu = {
        writableStore = true;
        writableStoreBacking = "volume";
        writableStoreSizeMB = 32768;
        volumes = [
          {
            image = "var.img";
            mountPoint = "/var";
            size = 16384;
          }
        ];
      };
      modules = [ ./workloads/runner.nix ];
    };

    agy = {
      engine = "qemu";
      node = "node-01";
      zone = "sandbox";
      ip = "10.20.40.13";
      slot = 32;
      cores = 2;
      memoryMB = 3072;
      sopsKeyFile = "/var/lib/sops-nix/guests/agy.age";
      ssh.user = "agy";
      qemu = {
        writableStore = true;
        writableStoreBacking = "volume";
        writableStoreSizeMB = 16384;
        volumes = [
          {
            image = "var.img";
            mountPoint = "/var";
            size = 24576;
          }
        ];
      };
      modules = [ ./workloads/agy ];
    };
  };
}
