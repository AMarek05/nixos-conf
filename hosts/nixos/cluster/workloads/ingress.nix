# Ingress workload: cluster-aware Caddy reverse proxy + wildcard ACME + Pangolin WireGuard/Newt.
{
  clusterMeta,
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  servSecrets = inputs.self + "/secrets/serv.yaml";
in
{
  imports = [
    inputs.nix-hypervisor.nixosModules.utility-ingress
    ./ingress-pangolin-wg.nix
  ];

  sops = {
    age.keyFile = "/var/lib/sops-nix/key.age";

    secrets = {
      "cloudflare_dns_key" = {
        sopsFile = servSecrets;
        owner = "acme";
        group = "acme";
        mode = "0400";
      };

      "newt_env" = {
        sopsFile = servSecrets;
        owner = "root";
        group = "root";
        mode = "0400";
      };
    };
  };

  services = {
    nix-hypervisor.ingress = {
      enable = true;
      acme = {
        enable = true;
        email = "amarek05@pm.me";
        dnsProvider = "cloudflare";
        environmentFile = pkgs.writeText "acme-cf-env" ''
          CLOUDFLARE_PROPAGATION_TIMEOUT=300
          CLOUDFLARE_POLLING_INTERVAL=5
          LEGO_DISABLE_CNAME_SUPPORT=true
        '';
        credentialFiles = {
          "CLOUDFLARE_DNS_API_TOKEN_FILE" = config.sops.secrets."cloudflare_dns_key".path;
        };
      };
    };

    # Raw WireGuard tunnel to Pangolin/Gerbil + nftables DNAT/SNAT (replaces OPNsense WG).
    # Populate `address`, `peerPublicKey`, `peerAllowedIPs`, and SOPS `pangolin_wg_key` from
    # OPNsense, then flip `enable = true` on cutover.
    pangolinWg = {
      enable = false;
      address = "100.89.137.2/24";
      endpoint = "pangolin.amarek.pl:51820";
      peerPublicKey = "REPLACE_WITH_PANGOLIN_GERBIL_PUBLIC_KEY";
      peerAllowedIPs = [ "100.89.137.0/24" ];
      extraTcpForwards = [
        {
          port = 2222;
          dest = "${clusterMeta.workloads.forgejo.ip}:2222";
          comment = "forgejo SSH";
        }
      ];
    };

    # Newt runs healthchecks alongside the raw WireGuard tunnel.
    newt = {
      enable = true;
      environmentFile = config.sops.secrets."newt_env".path;
    };
  };

  # Unprivileged LXC already runs inside a user namespace; disable nested PrivateUsers.
  systemd.services.newt.serviceConfig.PrivateUsers = lib.mkForce false;
}
