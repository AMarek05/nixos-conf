# nixos-oci — OCI Ampere A1 (aarch64) VPS, hosts the Pangolin reverse-proxy. nixos-anywhere install.
{
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    "${modulesPath}/virtualisation/oci-image.nix"
    ./oci
    ./default.nix
  ];

  sops.age.sshKeyPaths = [ "/var/lib/sops-nix/age_key" ];

  # Match nixos-server: SOPS reads from a dedicated file, not the host SSH key.
  networking.hostName = lib.mkForce "nixos-oci";

  security.sudo.wheelNeedsPassword = true;

  environment.systemPackages = with pkgs; [
    git
    neovim
    curl
  ];

  services.openssh.enable = true;
  services.openssh.ports = [ 2222 ];

  boot = {
    initrd.compressor = "zstd";
    initrd.compressorArgs = [
      "-19"
      "-T0"
    ];

    loader.grub.configurationLimit = 1;

    kernelPackages = lib.mkForce pkgs.linuxPackages;
  };

  fileSystems = {
    "/mnt/backup" = {
      device = "/dev/disk/by-id/scsi-360f690748c414c32978d1e2a986086dc-part2";
      fsType = "ext4";
      options = [
        "defaults"
        "nofail"
      ];
    };
  };

  swapDevices = [
    {
      device = "/dev/disk/by-id/scsi-360f690748c414c32978d1e2a986086dc-part1";
      priority = 10;
    }
  ];

  systemd.network.wait-online.extraArgs = [
    "--interface=enp0s6"
    "--ipv4"
  ];

  nixosModules.desktop.enable = false;
  nixosModules.gaming.enable = false;
  nixosModules.security.enable = false;
  nixosModules.vpn.enable = false;

  nixosModules.networking.syncthing.enable = false;
  nixosModules.shell.zsh.enable = false;
  nixosModules.shell.direnv.enable = false;
  nixosModules.shell.dconf.enable = false;
  nixosModules.system.packages.enable = false;

  system.stateVersion = lib.mkForce "26.05";
}
