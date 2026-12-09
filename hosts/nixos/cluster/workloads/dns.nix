# Cluster split-horizon DNS workload (Blocky, auto-wired from clusterMeta).
{ inputs, ... }:
{
  imports = [
    inputs.nix-hypervisor.nixosModules.utility-dns
  ];

  services.nix-hypervisor.dns = {
    enable = true;
    backend = "blocky";
    upstreams = [
      "1.1.1.1"
      "9.9.9.9"
    ];
    enablePrometheus = true;
  };
}
