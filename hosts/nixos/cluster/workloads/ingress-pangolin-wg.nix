# Kernel WireGuard tunnel + nftables DNAT/SNAT inside the `ingress` LXC for Pangolin.
# Replaces OPNsense's raw WireGuard + port-forward NAT so Pangolin resources keep targeting
# the exact WG tunnel IP while ingress forwards each port to the right workload IP.
{
  clusterMeta ? { },
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (lib) mkEnableOption mkOption types;
  cfg = config.services.pangolinWg;

  vhostForwards = lib.mapAttrsToList (sub: v: {
    inherit (v) port;
    dest = "${v.address}:${toString v.port}";
    comment = "${sub} (${v.workload})";
  }) (clusterMeta.vhosts or { });

  allTcpForwards = (lib.optionals cfg.forwardClusterVhosts vhostForwards) ++ cfg.extraTcpForwards;

  tcpPorts = map (f: f.port) allTcpForwards;

  dnatLines = map (
    f:
    "  iifname \"${cfg.interfaceName}\" tcp dport ${toString f.port} dnat to ${f.dest}"
    + lib.optionalString ((f.comment or null) != null) " comment \"${f.comment}\""
  ) allTcpForwards;

  nftRules = ''
    chain prerouting {
      type nat hook prerouting priority dstnat; policy accept;
    ${lib.concatStringsSep "\n" dnatLines}
    }

    chain forward {
      type filter hook forward priority filter; policy drop;
      ct state invalid drop
      ct state { established, related } accept
      iifname "${cfg.interfaceName}" oifname "eth0" ct status dnat accept
    }

    chain postrouting {
      type nat hook postrouting priority srcnat; policy accept;
      # Masquerade forwarded WG traffic as ingress (`10.20.20.10`) so replies return via wg0 and match node-01 zone policies.
      oifname "eth0" ct status dnat masquerade
    }
  '';
in
{
  options.services.pangolinWg = {
    enable = mkEnableOption "Pangolin raw WireGuard tunnel and nftables DNAT/masquerade in ingress";

    interfaceName = mkOption {
      type = types.str;
      default = "wg-pangolin";
      description = "Kernel WireGuard interface name created inside the ingress netns.";
    };

    address = mkOption {
      type = types.str;
      example = "100.89.137.2/24";
      description = "Local WireGuard tunnel IPv4/CIDR assigned to this peer in Pangolin.";
    };

    endpoint = mkOption {
      type = types.str;
      default = "pangolin.amarek.pl:51820";
      description = "Pangolin/Gerbil WireGuard UDP endpoint.";
    };

    peerPublicKey = mkOption {
      type = types.str;
      description = "Gerbil server WireGuard public key.";
    };

    peerAllowedIPs = mkOption {
      type = types.listOf types.str;
      default = [ "100.89.137.0/24" ];
      description = "CIDRs routed back to Gerbil over the WireGuard tunnel.";
    };

    persistentKeepalive = mkOption {
      type = types.ints.unsigned;
      default = 25;
      description = "WireGuard PersistentKeepalive interval in seconds.";
    };

    sopsSecretName = mkOption {
      type = types.str;
      default = "pangolin_wg_key";
      description = "SOPS secret key holding the raw WireGuard private key.";
    };

    sopsFile = mkOption {
      type = types.path;
      default = inputs.self + "/secrets/ingress.yaml";
      description = "SOPS file containing `sopsSecretName`.";
    };

    forwardClusterVhosts = mkOption {
      type = types.bool;
      default = true;
      description = "Auto-DNAT every `clusterMeta.vhosts` backend port arriving on the WG IP.";
    };

    extraTcpForwards = mkOption {
      type = types.listOf (
        types.submodule {
          options = {
            port = mkOption {
              type = types.port;
              description = "Incoming TCP port on the WireGuard tunnel IP.";
            };
            dest = mkOption {
              type = types.str;
              example = "10.20.20.11:2222";
              description = "Target `ip:port` destination.";
            };
            comment = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Optional nftables comment.";
            };
          };
        }
      );
      default = [ ];
      description = "Additional TCP DNAT rules (e.g. Forgejo SSH `:2222`).";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = builtins.length tcpPorts == builtins.length (lib.unique tcpPorts);
        message = "services.pangolinWg: duplicate TCP forward port detected across clusterMeta.vhosts and extraTcpForwards.";
      }
    ];

    sops.secrets.${cfg.sopsSecretName} = {
      inherit (cfg) sopsFile;
      owner = "systemd-network";
      group = "systemd-network";
      mode = "0400";
    };

    systemd.network = {
      config.networkConfig.IPv4Forwarding = true;

      netdevs."50-${cfg.interfaceName}" = {
        netdevConfig = {
          Kind = "wireguard";
          Name = cfg.interfaceName;
        };
        wireguardConfig = {
          PrivateKeyFile = config.sops.secrets.${cfg.sopsSecretName}.path;
          # Install kernel routes for all peer AllowedIPs (systemd-networkd does not add them by default).
          RouteTable = "main";
        };
        wireguardPeers = [
          {
            PublicKey = cfg.peerPublicKey;
            Endpoint = cfg.endpoint;
            AllowedIPs = cfg.peerAllowedIPs;
            PersistentKeepalive = cfg.persistentKeepalive;
          }
        ];
      };

      networks."50-${cfg.interfaceName}" = {
        matchConfig.Name = cfg.interfaceName;
        address = [ cfg.address ];
        linkConfig.RequiredForOnline = "no";
      };
    };

    networking.nftables = {
      enable = true;
      tables."pangolin-nat" = {
        family = "ip";
        content = nftRules;
      };
    };
  };
}
