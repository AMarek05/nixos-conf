# Ingress workload: cluster-aware Caddy reverse proxy + wildcard ACME + Newt (Pangolin tunnel).
{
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

  services.nix-hypervisor.ingress = {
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

  services.newt = {
    enable = true;
    environmentFile = config.sops.secrets."newt_env".path;
  };

  # Unprivileged LXC already runs inside a user namespace; disable nested PrivateUsers.
  systemd.services.newt.serviceConfig.PrivateUsers = lib.mkForce false;
}
