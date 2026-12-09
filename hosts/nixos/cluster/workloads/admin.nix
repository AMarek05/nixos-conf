# Tailscale subnet router and hardened SSH bastion workload.
{ inputs, ... }:
{
  imports = [
    inputs.nix-hypervisor.nixosModules.utility-admin-gateway
  ];

  services.nix-hypervisor.adminGateway = {
    enable = true;
    advertiseZones = [
      "infra"
      "svc"
      "sandbox"
    ];
    sshUser = "adam";
    # Authorized keys are already installed on `adam` by common/guest-base.nix.
    sshAuthorizedKeys = [ ];
  };
}
