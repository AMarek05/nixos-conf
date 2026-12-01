{ lib, pkgs, ... }:
{
  imports = [
    ./default.nix
    ./hardware/laptop-hardware.nix
    ./hardware/gpu/mesa.nix
  ];

  sops.age.sshKeyPaths = [ "/home/adam/.ssh/age" ];

  nixosModules.vpn.tailscale.enable = true;
  nixosModules.gaming.enable = true;
  nixosModules.security.tpm2.enable = true;

  networking.hostName = lib.mkForce "nixos-laptop";

  boot.loader.grub.enable = lib.mkForce false;
  boot.loader.systemd-boot.enable = lib.mkForce true;

  boot.kernelParams = [ "i915.enable_dpcd_backlight=3" ];

  programs.kdeconnect.enable = true;

  services.upower.enable = true;
  systemd.tmpfiles.rules = [
    "w /sys/class/power_supply/BAT1/charge_control_end_threshold - - - - 85"
  ];

  services.udisks2.enable = true;
  services.gvfs.enable = true;
  services.tumbler.enable = true;
  zramSwap.enable = true;

  boot.kernelPackages = pkgs.linuxPackages_zen;
  system.stateVersion = "25.05";
}
