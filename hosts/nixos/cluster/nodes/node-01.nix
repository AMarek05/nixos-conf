# Bare-metal hypervisor host configuration for node-01.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  sshKeys = import ../common/ssh-keys.nix;
  uplink = config.virtualisation.nix-hypervisor.network.uplinkInterface;
in
{
  imports = [
    inputs.nix-hypervisor.nixosModules.utility-host-oob-tailscale
    ../../default.nix
    ../../hardware/node-01-hardware.nix
  ];

  # Reuse nixos-server's dedicated SOPS key file instead of /etc/ssh host key.
  sops.age.sshKeyPaths = lib.mkForce [ "/var/lib/sops-nix/age_key" ];

  # Disable workstation/desktop modules inherited via hosts/nixos/default.nix.
  # Disable nixosModules.networking so NetworkManager never fights systemd-networkd.
  nixosModules = {
    desktop.enable = false;
    gaming.enable = false;
    security.enable = false;
    vpn.enable = false;
    networking.enable = false;
  };

  boot = {
    loader = {
      grub.enable = false;
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };
    # Preload wireguard so unprivileged LXC `ingress` can create kernel wg0 in its netns.
    kernelModules = [ "wireguard" ];
    kernelPackages = lib.mkForce pkgs.linuxPackages;
    kernelParams = [
      "console=tty1"
      "console=ttyS0,115200"
    ];
  };

  # Shared media directory on node-01 rootfs for media/arr/manga idmapped bind mounts.
  systemd.tmpfiles.rules = [
    "d /var/lib/nix-hypervisor/shared 0755 root root - -"
    "d /var/lib/nix-hypervisor/shared/media 0775 root root - -"
    "d /var/lib/nix-hypervisor/shared/media/manga 0775 root root - -"
  ];

  # Ensure host Intel iGPU driver initializes /dev/dri/renderD128 for media LXC QSV passthrough.
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver
      intel-vaapi-driver
      libvdpau-va-gl
    ];
  };

  # Static home LAN uplink managed by systemd-networkd alongside zone bridges.
  networking.useDHCP = false;
  systemd.network.networks."10-uplink" = {
    matchConfig.Name = uplink;
    address = [ "192.168.18.20/24" ];
    gateway = [ "192.168.18.1" ];
    dns = config.networking.nameservers;
    linkConfig.RequiredForOnline = "routable";
  };

  # Allow direct LAN SSH/deploy-rs access from home LAN; br-infra SSH is opened via zone config.
  networking.firewall.interfaces.${uplink}.allowedTCPPorts = [ 22 ];

  users.users.root.openssh.authorizedKeys.keys = sshKeys;

  services = {
    resolved.enable = true;

    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };

    # Out-of-band break-glass Tailscale (zero advertised routes; no conflict with admin LXC).
    nix-hypervisor.oobTailscale = {
      enable = true;
      hostname = "node-01-oob";
    };
  };

  nix.settings = {
    max-jobs = lib.mkForce 2;
    cores = lib.mkForce 6;
  };

  environment.systemPackages = with pkgs; [
    btop
    htop
    intel-gpu-tools
    nftables
    tmux
  ];

  system.stateVersion = lib.mkForce "25.11";
}
